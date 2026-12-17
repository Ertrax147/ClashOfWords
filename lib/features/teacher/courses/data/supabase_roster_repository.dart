import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/supabase/api_error.dart';
import '../domain/course.dart';
import '../domain/roster_repository.dart';
import '../domain/student_account.dart';

/// Función que invoca una Edge Function de Supabase para el roster del profesor.
typedef RosterFunctionInvoker = Future<Map<String, dynamic>> Function(
  String functionName,
  Map<String, dynamic> body,
);

/// Cursos y estudiantes del profesor conectados a Supabase y a la Edge Function
/// `crear-estudiante` (CU-14, API-22 a API-25).
class SupabaseRosterRepository implements RosterRepository {
  /// Crea el repositorio remoto de cursos y estudiantes.
  SupabaseRosterRepository({
    required RosterRepository localFallback,
    RosterFunctionInvoker? invokeFunction,
    SupabaseClient? client,
  }) : _localFallback = localFallback,
       _invokeFunction = invokeFunction,
       _client = client;

  final RosterRepository _localFallback;
  final RosterFunctionInvoker? _invokeFunction;
  final SupabaseClient? _client;

  SupabaseClient get _supabase => _client ?? Supabase.instance.client;

  Course _courseFromRow(Map<String, dynamic> row) => Course(
    id: row['id'] as String,
    name: row['nombre'] as String,
    year: (row['anio'] as num).toInt(),
  );

  StudentAccount _studentFromRow(Map<String, dynamic> row) => StudentAccount(
    id: row['id'] as String,
    username: row['nombre_usuario'] as String,
    courseId: row['curso_id'] as String,
    coins: (row['coins'] as num?)?.toInt() ?? initialStudentCoins,
  );

  @override
  Future<List<Course>> courses() async {
    try {
      final res = await _supabase
          .from('curso')
          .select('id, nombre, anio')
          .order('anio', ascending: false);
      return (res as List)
          .map((e) => _courseFromRow(Map<String, dynamic>.from(e as Map)))
          .toList();
    } on Object {
      return _localFallback.courses();
    }
  }

  @override
  Future<Course> createCourse(String name, int year) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || year <= 0) {
      throw const RosterException(validationErrorCode);
    }
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) {
        return _localFallback.createCourse(name, year);
      }
      final res = await _supabase
          .from('curso')
          .insert({
            'profesor_id': user.id,
            'nombre': trimmed,
            'anio': year,
          })
          .select('id, nombre, anio')
          .single();
      return _courseFromRow(Map<String, dynamic>.from(res as Map));
    } on RosterException {
      rethrow;
    } on Object {
      return _localFallback.createCourse(name, year);
    }
  }

  @override
  Future<List<StudentAccount>> students(String courseId) async {
    try {
      final res = await _supabase
          .from('estudiante')
          .select('id, nombre_usuario, curso_id, coins')
          .eq('curso_id', courseId)
          .eq('activo', true)
          .order('nombre_usuario', ascending: true);
      return (res as List)
          .map((e) => _studentFromRow(Map<String, dynamic>.from(e as Map)))
          .toList();
    } on Object {
      return _localFallback.students(courseId);
    }
  }

  @override
  Future<StudentAccount> createStudent(String username, String courseId) async {
    final normalized = username.trim().toLowerCase();
    if (normalized.isEmpty) {
      throw const RosterException(validationErrorCode);
    }
    final body = <String, dynamic>{
      'nombre_usuario': normalized,
      'curso_id': courseId,
    };
    try {
      final custom = _invokeFunction;
      final Map<String, dynamic> data;
      if (custom != null) {
        data = await custom('crear-estudiante', body);
      } else {
        final response = await _supabase.functions.invoke('crear-estudiante', body: body);
        final raw = response.data;
        data = raw is Map<String, dynamic>
            ? raw
            : (raw is Map ? Map<String, dynamic>.from(raw) : const {});
      }
      final row = data['estudiante'];
      if (row is Map<String, dynamic>) return _studentFromRow(row);
      if (row is Map) return _studentFromRow(Map<String, dynamic>.from(row));
      throw const RosterException(storageErrorCode);
    } on FunctionException catch (e) {
      final apiError = ApiError.fromBody(e.details, statusCode: e.status);
      throw switch (apiError.codigo) {
        validationErrorCode => const RosterException(validationErrorCode),
        courseNotFoundCode => const RosterException(courseNotFoundCode),
        usernameTakenCode => const RosterException(usernameTakenCode),
        _ => const RosterException(storageErrorCode),
      };
    } on RosterException {
      rethrow;
    } on Object {
      return _localFallback.createStudent(username, courseId);
    }
  }

  @override
  Future<StudentAccount> moveStudent(String username, String courseId) async {
    final normalized = username.trim().toLowerCase();
    try {
      final res = await _supabase
          .from('estudiante')
          .update({'curso_id': courseId})
          .eq('nombre_usuario', normalized)
          .select('id, nombre_usuario, curso_id, coins')
          .maybeSingle();
      if (res == null) {
        throw const RosterException(studentNotFoundCode);
      }
      return _studentFromRow(Map<String, dynamic>.from(res as Map));
    } on RosterException {
      rethrow;
    } on Object {
      return _localFallback.moveStudent(username, courseId);
    }
  }

  @override
  Future<void> deleteStudent(String username) async {
    final normalized = username.trim().toLowerCase();
    try {
      await _supabase.functions.invoke(
        'eliminar-estudiante',
        body: {'nombre_usuario': normalized},
      );
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('profile_$normalized');
      await prefs.remove('collection_$normalized');
    } on Object {
      return _localFallback.deleteStudent(username);
    }
  }
}
