import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../auth/data/local_auth_repository.dart';
import '../domain/course.dart';
import '../domain/roster_repository.dart';
import '../domain/student_account.dart';

/// Guarda los cursos y los estudiantes en la tablet (CU-14, RNF-05).
///
/// Sustituye a API-22 a API-25 mientras no exista el backend. Los perfiles de
/// estudiante se crean con [LocalAuthRepository.createStudentProfile], en el
/// mismo almacén que lee el login local, así que un estudiante dado de alta
/// acá puede entrar con su nombre de usuario (AC-T009-3).
///
/// Los cursos y los datos de [StudentAccount] se guardan en las claves de esta
/// clase; el perfil del login no los repite.
class LocalRosterRepository implements RosterRepository {
  /// Crea el repositorio. [authRepository] es la capa que comparte el
  /// almacén de perfiles con el login del estudiante.
  ///
  /// [write] reemplaza la escritura en `SharedPreferences` y existe para que
  /// los tests simulen fallos de almacenamiento; en producción se omite.
  LocalRosterRepository({
    required this.authRepository,
    Future<bool> Function(String key, String value)? write,
  }) : _write = write ?? _writeToPrefs;

  /// Login local, dueño del almacén de perfiles de estudiante.
  final LocalAuthRepository authRepository;

  final Future<bool> Function(String key, String value) _write;

  static Future<bool> _writeToPrefs(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.setString(key, value);
  }

  static const _coursesKey = 'roster_courses';
  static const _studentsKey = 'roster_students';

  // El reloj de la tablet puede tener menos resolución que un microsegundo:
  // el contador evita repetir el id de dos cursos creados seguidos.
  static int _idSequence = 0;

  @override
  Future<List<Course>> courses() async {
    final prefs = await SharedPreferences.getInstance();
    return _loadCourses(prefs);
  }

  @override
  Future<Course> createCourse(String name, int year) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || year <= 0) {
      throw const RosterException(validationErrorCode);
    }
    final prefs = await SharedPreferences.getInstance();
    final courses = _loadCourses(prefs);
    final course = Course(id: _newId(), name: trimmed, year: year);
    if (!await _saveCourses([...courses, course])) {
      throw const RosterException(storageErrorCode);
    }
    return course;
  }

  @override
  Future<List<StudentAccount>> students(String courseId) async {
    final prefs = await SharedPreferences.getInstance();
    if (!_loadCourses(prefs).any((course) => course.id == courseId)) {
      throw const RosterException(courseNotFoundCode);
    }
    return [
      for (final student in _loadStudents(prefs))
        if (student.courseId == courseId) student,
    ];
  }

  @override
  Future<StudentAccount> createStudent(String username, String courseId) async {
    final normalized = username.trim().toLowerCase();
    if (normalized.isEmpty) throw const RosterException(validationErrorCode);
    final prefs = await SharedPreferences.getInstance();
    if (!_loadCourses(prefs).any((course) => course.id == courseId)) {
      throw const RosterException(courseNotFoundCode);
    }
    final students = _loadStudents(prefs);
    if (students.any((student) => student.username == normalized)) {
      throw const RosterException(usernameTakenCode);
    }
    final profile = await authRepository.createStudentProfile(
      normalized,
      courseId: courseId,
    );
    if (profile == null) throw const RosterException(usernameTakenCode);
    final student = StudentAccount(
      id: profile.id,
      username: profile.username,
      courseId: courseId,
    );
    if (!await _saveStudents([...students, student])) {
      // Compensación: el perfil del login ya existe, así que se borra para
      // no dejar el nombre ocupado sin estudiante en el curso (CR-03).
      await authRepository.removeStudentProfile(normalized);
      throw const RosterException(storageErrorCode);
    }
    return student;
  }

  @override
  Future<StudentAccount> moveStudent(String username, String courseId) async {
    final normalized = username.trim().toLowerCase();
    final prefs = await SharedPreferences.getInstance();
    if (!_loadCourses(prefs).any((course) => course.id == courseId)) {
      throw const RosterException(courseNotFoundCode);
    }
    final students = _loadStudents(prefs);
    final index = students.indexWhere((s) => s.username == normalized);
    if (index < 0) throw const RosterException(studentNotFoundCode);
    final moved = StudentAccount(
      id: students[index].id,
      username: normalized,
      courseId: courseId,
      coins: students[index].coins,
    );
    students[index] = moved;
    if (!await _saveStudents(students)) {
      throw const RosterException(storageErrorCode);
    }
    await authRepository.moveStudentProfile(normalized, courseId: courseId);
    return moved;
  }

  @override
  Future<void> deleteStudent(String username) async {
    final normalized = username.trim().toLowerCase();
    final prefs = await SharedPreferences.getInstance();
    final students = _loadStudents(prefs);
    if (!students.any((student) => student.username == normalized)) {
      throw const RosterException(studentNotFoundCode);
    }
    final remaining = [
      for (final student in students)
        if (student.username != normalized) student,
    ];
    if (!await _saveStudents(remaining)) {
      throw const RosterException(storageErrorCode);
    }
    await authRepository.removeStudentProfile(normalized);
    // Datos de la cuenta que guarda la tablet, por nombre de usuario.
    for (final key in [
      'profile_$normalized',
      'collection_$normalized',
      'match_history_$normalized',
      'shop_purchases_$normalized',
      'shop_redeemed_$normalized',
    ]) {
      await prefs.remove(key);
    }
  }

  List<Course> _loadCourses(SharedPreferences prefs) {
    final raw = prefs.getString(_coursesKey);
    if (raw == null) return [];
    try {
      final json = jsonDecode(raw) as List<dynamic>;
      return [
        for (final value in json)
          _courseFromJson(value as Map<String, dynamic>),
      ];
    } on Object {
      // Datos dañados: se empieza sin cursos en vez de romper el panel.
      return [];
    }
  }

  Future<bool> _saveCourses(List<Course> courses) => _write(
    _coursesKey,
    jsonEncode([for (final course in courses) _courseToJson(course)]),
  );

  List<StudentAccount> _loadStudents(SharedPreferences prefs) {
    final raw = prefs.getString(_studentsKey);
    if (raw == null) return [];
    try {
      final json = jsonDecode(raw) as List<dynamic>;
      return [
        for (final value in json)
          _studentFromJson(value as Map<String, dynamic>),
      ];
    } on Object {
      // Datos dañados: se empieza sin estudiantes en vez de romper el panel.
      return [];
    }
  }

  Future<bool> _saveStudents(List<StudentAccount> students) => _write(
    _studentsKey,
    jsonEncode([for (final student in students) _studentToJson(student)]),
  );

  Map<String, dynamic> _courseToJson(Course course) => {
    'id': course.id,
    'name': course.name,
    'year': course.year,
  };

  Course _courseFromJson(Map<String, dynamic> json) => Course(
    id: json['id'] as String,
    name: json['name'] as String,
    year: json['year'] as int,
  );

  Map<String, dynamic> _studentToJson(StudentAccount student) => {
    'id': student.id,
    'username': student.username,
    'courseId': student.courseId,
    'coins': student.coins,
  };

  StudentAccount _studentFromJson(Map<String, dynamic> json) => StudentAccount(
    id: json['id'] as String,
    username: json['username'] as String,
    courseId: json['courseId'] as String,
    coins: json['coins'] as int? ?? initialStudentCoins,
  );

  String _newId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_idSequence++}';
}
