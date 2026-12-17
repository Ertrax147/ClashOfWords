import 'package:supabase_flutter/supabase_flutter.dart' hide AuthException;

import '../../../core/supabase/api_error.dart';
import '../domain/app_user.dart';
import '../domain/auth_repository.dart';
import 'local_auth_repository.dart';

/// Función que invoca una Edge Function de Supabase y devuelve su cuerpo JSON.
/// Permite desacoplar la red en pruebas unitarias.
typedef EdgeFunctionInvoker = Future<Map<String, dynamic>> Function(
  String functionName,
  Map<String, dynamic> body,
);

/// Función que establece la sesión de Supabase usando un `refresh_token`.
typedef SessionSetter = Future<void> Function(String refreshToken);

/// Desafío en memoria del login remoto del profesor, conservando las
/// credenciales verificadas para completar el segundo paso con el PIN.
class RemoteTeacherChallenge extends TeacherChallenge {
  /// Crea el desafío remoto.
  const RemoteTeacherChallenge({
    required super.id,
    required super.displayName,
    required this.email,
    required this.password,
  });

  /// Correo normalizado validado en el primer paso.
  final String email;

  /// Contraseña validada en el primer paso.
  final String password;
}

/// Repositorio de autenticación conectado a Supabase Edge Functions (RF-01).
class SupabaseAuthRepository implements AuthRepository {
  /// Crea el repositorio remoto.
  SupabaseAuthRepository({
    required LocalAuthRepository localFallback,
    EdgeFunctionInvoker? invokeFunction,
    SessionSetter? setSession,
    SupabaseClient? client,
  }) : _localFallback = localFallback,
       _client = client,
       _invokeFunction = invokeFunction,
       _setSession = setSession;

  final LocalAuthRepository _localFallback;
  final SupabaseClient? _client;
  final EdgeFunctionInvoker? _invokeFunction;
  final SessionSetter? _setSession;

  SupabaseClient get _supabase => _client ?? Supabase.instance.client;

  Future<Map<String, dynamic>> _callFunction(
    String functionName,
    Map<String, dynamic> body,
  ) async {
    final custom = _invokeFunction;
    if (custom != null) return custom(functionName, body);
    try {
      final response = await _supabase.functions.invoke(functionName, body: body);
      final data = response.data;
      if (data is Map<String, dynamic>) return data;
      if (data is Map) return Map<String, dynamic>.from(data);
      return const {};
    } on FunctionException catch (e) {
      throw ApiError.fromBody(e.details, statusCode: e.status);
    }
  }

  Future<void> _applySession(String refreshToken) async {
    final custom = _setSession;
    if (custom != null) {
      await custom(refreshToken);
      return;
    }
    await _supabase.auth.setSession(refreshToken);
  }

  @override
  Future<AppUser?> restoreSession() async {
    if (_client != null || _invokeFunction == null) {
      final session = _supabase.auth.currentSession;
      if (session != null && !session.isExpired) {
        try {
          final prof = await _supabase
              .from('profesor')
              .select('id, nombre_usuario')
              .eq('id', session.user.id)
              .maybeSingle();
          if (prof != null) {
            return Teacher(
              id: prof['id'] as String,
              displayName: prof['nombre_usuario'] as String,
            );
          }
          final est = await _supabase
              .from('estudiante')
              .select('id, nombre_usuario, curso_id, activo')
              .eq('id', session.user.id)
              .maybeSingle();
          if (est != null && est['activo'] == true) {
            return Student(
              id: est['id'] as String,
              username: est['nombre_usuario'] as String,
              courseId: (est['curso_id'] as String?) ?? '',
            );
          }
        } on Object {
          final meta = session.user.userMetadata;
          final fallbackName =
              (meta?['nombre_usuario'] as String?) ??
              session.user.email ??
              'Teacher';
          return Teacher(id: session.user.id, displayName: fallbackName);
        }
      }
    }
    return _localFallback.restoreSession();
  }

  @override
  Future<Student> signInStudent(String username) async {
    final normalized = username.trim().toLowerCase();
    try {
      final data = await _callFunction('login-estudiante', {
        'nombre_usuario': normalized,
      });
      final est = data['estudiante'];
      final session = data['session'];
      if (est is! Map || session is! Map) {
        throw const AuthException(invalidCredentialsCode);
      }
      final estMap = Map<String, dynamic>.from(est);
      final sessionMap = Map<String, dynamic>.from(session);
      final id = estMap['id'] as String?;
      final name = estMap['nombre_usuario'] as String?;
      final courseId = (estMap['curso_id'] as String?) ?? '';
      final refreshToken = sessionMap['refresh_token'] as String?;
      if (id == null ||
          id.isEmpty ||
          name == null ||
          name.isEmpty ||
          refreshToken == null ||
          refreshToken.isEmpty) {
        throw const AuthException(invalidCredentialsCode);
      }

      await _applySession(refreshToken);
      return Student(id: id, username: name, courseId: courseId);
    } on ApiError catch (e) {
      throw AuthException(e.codigo);
    } on AuthException {
      rethrow;
    } on Object {
      throw const AuthException('NETWORK_ERROR');
    }
  }

  @override
  Future<TeacherChallenge> signInTeacher(String email, String password) async {
    final normalizedEmail = email.trim().toLowerCase();
    try {
      final data = await _callFunction('login-profesor', {
        'paso': 'credenciales',
        'email': normalizedEmail,
        'password': password,
      });
      final profesor = data['profesor'];
      if (data['requiere_pin'] != true || profesor is! Map) {
        throw const AuthException(invalidCredentialsCode);
      }
      final profesorMap = Map<String, dynamic>.from(profesor);
      final id = profesorMap['id'] as String?;
      final displayName = profesorMap['nombre_usuario'] as String?;
      if (id == null || id.isEmpty || displayName == null || displayName.isEmpty) {
        throw const AuthException(invalidCredentialsCode);
      }
      return RemoteTeacherChallenge(
        id: id,
        displayName: displayName,
        email: normalizedEmail,
        password: password,
      );
    } on ApiError catch (e) {
      throw AuthException(e.codigo);
    } on AuthException {
      rethrow;
    } on Object {
      throw const AuthException('NETWORK_ERROR');
    }
  }

  @override
  Future<Teacher> verifyTeacherCode(
    TeacherChallenge challenge,
    String code,
  ) async {
    if (challenge is! RemoteTeacherChallenge) {
      return _localFallback.verifyTeacherCode(challenge, code);
    }
    try {
      final data = await _callFunction('login-profesor', {
        'paso': 'verificar_pin',
        'email': challenge.email,
        'password': challenge.password,
        'pin': code.trim(),
      });
      final profesor = data['profesor'];
      final session = data['session'];
      if (profesor is! Map || session is! Map) {
        throw const AuthException(invalidCredentialsCode);
      }
      final profesorMap = Map<String, dynamic>.from(profesor);
      final sessionMap = Map<String, dynamic>.from(session);
      final id = profesorMap['id'] as String?;
      final displayName = profesorMap['nombre_usuario'] as String?;
      final refreshToken = sessionMap['refresh_token'] as String?;
      if (id == null ||
          displayName == null ||
          refreshToken == null ||
          refreshToken.isEmpty) {
        throw const AuthException(invalidCredentialsCode);
      }

      await _applySession(refreshToken);
      return Teacher(id: id, displayName: displayName);
    } on ApiError catch (e) {
      throw AuthException(e.codigo);
    } on AuthException {
      rethrow;
    } on Object {
      throw const AuthException('NETWORK_ERROR');
    }
  }

  @override
  Future<void> signOut() async {
    if (_client != null || _invokeFunction == null) {
      if (_supabase.auth.currentSession != null) {
        await _supabase.auth.signOut();
      }
    }
    await _localFallback.signOut();
  }
}
