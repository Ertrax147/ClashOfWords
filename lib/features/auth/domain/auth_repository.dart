import 'app_user.dart';

/// Código de [AuthException] cuando las credenciales, el PIN o el código de
/// seguridad no calzan.
const invalidCredentialsCode = 'INVALID_CREDENTIALS';

/// Error al autenticar, con un código estable para traducirlo en la
/// interfaz (ver el futuro contrato de la API en `CLAUDE.md`).
class AuthException implements Exception {
  /// Crea el error con su [code].
  const AuthException(this.code);

  /// Código del error, por ejemplo [invalidCredentialsCode].
  final String code;

  @override
  String toString() => 'AuthException($code)';
}

/// Paso intermedio del login del profesor: las credenciales ya calzaron y
/// falta el código de seguridad.
class TeacherChallenge {
  /// Crea el desafío pendiente para el profesor [id]/[displayName].
  const TeacherChallenge({required this.id, required this.displayName});

  /// Identificador de la cuenta, para terminar el login en
  /// [AuthRepository.verifyTeacherCode].
  final String id;

  /// Nombre para mostrar mientras se pide el código.
  final String displayName;
}

/// Dónde se guarda y valida la sesión (RF-01).
///
/// Hoy la implementación es local y sin conexión; cuando exista Supabase,
/// esto pasará por sus Edge Functions (ver `CLAUDE.md`).
abstract interface class AuthRepository {
  /// La sesión guardada en la tablet, o `null` si nadie inició sesión.
  Future<AppUser?> restoreSession();

  /// Entra como estudiante con [username]: crea el perfil si no existía y
  /// lo deja guardado en la tablet.
  Future<Student> signInStudent(String username);

  /// Primer paso del login del profesor: valida las credenciales y
  /// devuelve el desafío pendiente. Lanza [AuthException] si no calzan.
  Future<TeacherChallenge> signInTeacher(String email, String password);

  /// Segundo paso: valida el código de seguridad del [challenge]. Lanza
  /// [AuthException] si no calza.
  Future<Teacher> verifyTeacherCode(TeacherChallenge challenge, String code);

  /// Cierra la sesión.
  Future<void> signOut();
}
