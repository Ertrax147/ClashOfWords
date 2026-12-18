import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/supabase/supabase_config.dart';
import 'data/local_auth_repository.dart';
import 'data/supabase_auth_repository.dart';
import 'domain/app_user.dart';
import 'domain/auth_repository.dart';

/// Código de seguridad del profesor demo: nunca en el repo, se pasa con
/// `--dart-define=TEACHER_PIN=...` (RF-01).
final teacherPinProvider = Provider<String>(
  (ref) => const String.fromEnvironment('TEACHER_PIN'),
);

/// Repositorio local de respaldo para modo sin conexión y tests.
final localAuthRepositoryProvider = Provider<LocalAuthRepository>(
  (ref) => LocalAuthRepository(teacherPin: ref.watch(teacherPinProvider)),
);

/// Repositorio de sesión que usa la app. Usa Supabase cuando está configurado
/// e inicializado, y cae a [LocalAuthRepository] en modo sin conexión o tests.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final local = ref.watch(localAuthRepositoryProvider);
  if (SupabaseConfig.isConfigured && SupabaseConfig.isInitialized) {
    return SupabaseAuthRepository(localFallback: local);
  }
  return local;
});

/// Sesión activa, restaurada al abrir la app (RF-01).
class SessionController extends AsyncNotifier<AppUser?> {
  @override
  Future<AppUser?> build() =>
      ref.watch(authRepositoryProvider).restoreSession();

  /// Entra como estudiante con [username]: crea el perfil si no existía.
  Future<void> signInStudent(String username) async {
    final student = await ref
        .read(authRepositoryProvider)
        .signInStudent(username);
    state = AsyncValue.data(student);
  }

  /// Primer paso del login del profesor: credenciales. Lanza
  /// [AuthException] si no calzan.
  Future<TeacherChallenge> signInTeacher(String email, String password) =>
      ref.read(authRepositoryProvider).signInTeacher(email, password);

  /// Segundo paso: el código de seguridad. Lanza [AuthException] si no
  /// calza.
  Future<void> verifyTeacherCode(
    TeacherChallenge challenge,
    String code,
  ) async {
    final teacher = await ref
        .read(authRepositoryProvider)
        .verifyTeacherCode(challenge, code);
    state = AsyncValue.data(teacher);
  }

  /// Cierra la sesión.
  Future<void> signOut() async {
    await ref.read(authRepositoryProvider).signOut();
    state = const AsyncValue.data(null);
  }
}

/// Sesión activa de la app.
final sessionProvider = AsyncNotifierProvider<SessionController, AppUser?>(
  SessionController.new,
);

/// Explica en inglés, para la pantalla, qué salió mal al autenticar.
String explainAuthError(String code) => switch (code) {
  invalidCredentialsCode => 'Incorrect credentials or security code.',
  'NETWORK_ERROR' => 'Could not connect to the server. Check your connection.',
  _ => 'Something went wrong. Please try again.',
};

/// Como [explainAuthError], pero para el login del estudiante, que solo usa
/// el nombre de usuario.
String explainStudentAuthError(String code) => switch (code) {
  invalidCredentialsCode =>
    'Username not found. Check it with your teacher.',
  _ => explainAuthError(code),
};
