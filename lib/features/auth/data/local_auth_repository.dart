import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/app_user.dart';
import '../domain/auth_repository.dart';

/// Guarda la sesión y los perfiles de estudiante en la tablet, sin conexión
/// (RF-01, RNF-05).
///
/// El profesor es uno solo, de demostración, mientras no exista el backend
/// real (ver `CLAUDE.md`): sus credenciales no son secretas, pero su
/// [teacherPin] sí, y nunca va en el repositorio.
class LocalAuthRepository implements AuthRepository {
  /// Crea el repositorio. [teacherPin] viene de
  /// `--dart-define=TEACHER_PIN=...`.
  const LocalAuthRepository({required this.teacherPin});

  /// Código de seguridad del profesor demo.
  final String teacherPin;

  /// Email del profesor demo.
  static const demoTeacherEmail = 'teacher@clashofwords.local';

  /// Contraseña del profesor demo.
  static const demoTeacherPassword = 'demo1234';

  static const _demoTeacherId = 'demo-teacher';
  static const _demoTeacherName = 'Demo Teacher';

  static const _studentsKey = 'auth_students';
  static const _sessionKey = 'auth_session';

  @override
  Future<AppUser?> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_sessionKey);
    if (raw == null) return null;
    try {
      final session = jsonDecode(raw) as Map<String, dynamic>;
      return switch (session['role']) {
        'teacher' => Teacher(
          id: session['id'] as String,
          displayName: session['displayName'] as String,
        ),
        'student' => _loadStudents(prefs)[session['username']],
        _ => null,
      };
    } on Object {
      // Sesión dañada: se trata como si no hubiera ninguna.
      return null;
    }
  }

  @override
  Future<Student> signInStudent(String username) async {
    final prefs = await SharedPreferences.getInstance();
    final normalized = username.trim().toLowerCase();
    final students = _loadStudents(prefs);
    final student =
        students[normalized] ??
        Student(id: _newId(), username: normalized, courseId: '');
    students[normalized] = student;
    await _saveStudents(prefs, students);
    await prefs.setString(
      _sessionKey,
      jsonEncode({'role': 'student', 'username': normalized}),
    );
    return student;
  }

  /// Registra el perfil del estudiante que crea el profesor en el panel, en
  /// el mismo almacén que lee [signInStudent] (AC-T009-3, CU-14).
  ///
  /// Es una ampliación mínima de esta capa local: cuando exista Supabase, el
  /// alta de estudiantes pasará por `POST /estudiantes` (API-25). El nombre
  /// se normaliza igual que en el login y [courseId] queda guardado para que
  /// la sesión del estudiante conozca su curso.
  ///
  /// Devuelve `null` si ya hay un perfil con ese nombre, para que el panel lo
  /// informe como `USERNAME_TAKEN` sin duplicar los códigos de error del
  /// contrato. El llamador valida que el nombre no esté vacío.
  Future<Student?> createStudentProfile(
    String username, {
    required String courseId,
  }) async {
    final normalized = username.trim().toLowerCase();
    if (normalized.isEmpty) {
      throw ArgumentError.value(username, 'username', 'cannot be empty');
    }
    final prefs = await SharedPreferences.getInstance();
    final students = _loadStudents(prefs);
    if (students.containsKey(normalized)) return null;
    final student = Student(
      id: _newId(),
      username: normalized,
      courseId: courseId,
    );
    students[normalized] = student;
    await _saveStudents(prefs, students);
    return student;
  }

  /// Borra el perfil que acaba de crear el panel del profesor cuando la
  /// escritura del roster falla, para no dejar el nombre de usuario ocupado
  /// sin estudiante (compensación local, AC-T009-3, CR-03).
  ///
  /// No toca la sesión guardada. Es parte de la misma ampliación local que
  /// [createStudentProfile]; con Supabase la operación será del backend.
  Future<void> removeStudentProfile(String username) async {
    final normalized = username.trim().toLowerCase();
    final prefs = await SharedPreferences.getInstance();
    final students = _loadStudents(prefs);
    if (students.remove(normalized) == null) return;
    await _saveStudents(prefs, students);
  }

  /// Cambia el curso guardado en el perfil de [username], para que la sesión
  /// del estudiante conozca su curso nuevo (CU-14). Con Supabase será una
  /// operación del backend. Devuelve `false` si no hay perfil con ese nombre.
  Future<bool> moveStudentProfile(
    String username, {
    required String courseId,
  }) async {
    final normalized = username.trim().toLowerCase();
    final prefs = await SharedPreferences.getInstance();
    final students = _loadStudents(prefs);
    final current = students[normalized];
    if (current == null) return false;
    students[normalized] = Student(
      id: current.id,
      username: current.username,
      courseId: courseId,
    );
    await _saveStudents(prefs, students);
    return true;
  }

  @override
  Future<TeacherChallenge> signInTeacher(String email, String password) async {
    final normalized = email.trim().toLowerCase();
    if (normalized != demoTeacherEmail || password != demoTeacherPassword) {
      throw const AuthException(invalidCredentialsCode);
    }
    return const TeacherChallenge(
      id: _demoTeacherId,
      displayName: _demoTeacherName,
    );
  }

  @override
  Future<Teacher> verifyTeacherCode(
    TeacherChallenge challenge,
    String code,
  ) async {
    if (teacherPin.isEmpty || code != teacherPin) {
      throw const AuthException(invalidCredentialsCode);
    }
    final teacher = Teacher(
      id: challenge.id,
      displayName: challenge.displayName,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _sessionKey,
      jsonEncode({
        'role': 'teacher',
        'id': teacher.id,
        'displayName': teacher.displayName,
      }),
    );
    return teacher;
  }

  @override
  Future<void> signOut() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
  }

  Map<String, Student> _loadStudents(SharedPreferences prefs) {
    final raw = prefs.getString(_studentsKey);
    if (raw == null) return {};
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return json.map(
        (username, value) =>
            MapEntry(username, _studentFromJson(value as Map<String, dynamic>)),
      );
    } on Object {
      return {};
    }
  }

  Future<void> _saveStudents(
    SharedPreferences prefs,
    Map<String, Student> students,
  ) => prefs.setString(
    _studentsKey,
    jsonEncode(
      students.map(
        (username, student) => MapEntry(username, _studentToJson(student)),
      ),
    ),
  );

  Map<String, dynamic> _studentToJson(Student student) => {
    'id': student.id,
    'username': student.username,
    'courseId': student.courseId,
  };

  Student _studentFromJson(Map<String, dynamic> json) => Student(
    id: json['id'] as String,
    username: json['username'] as String,
    courseId: json['courseId'] as String? ?? '',
  );

  String _newId() => DateTime.now().microsecondsSinceEpoch.toString();
}
