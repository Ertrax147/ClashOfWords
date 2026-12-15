import '../../../profile/domain/player_profile.dart';

/// Coins con los que nace un estudiante creado por el profesor (API-25).
///
/// Es el mismo saldo inicial de un perfil nuevo ([initialCoinsBalance]).
const initialStudentCoins = initialCoinsBalance;

/// Estudiante creado por el profesor, tal como lo devuelve API-25 (CU-14).
class StudentAccount {
  /// Crea el estudiante. [coins] parte en [initialStudentCoins], igual que un
  /// perfil nuevo (RF-12).
  const StudentAccount({
    required this.id,
    required this.username,
    required this.courseId,
    this.coins = initialStudentCoins,
  });

  /// Identificador del perfil, el mismo que usa el login local.
  final String id;

  /// Nombre de usuario, ya normalizado (trim y minúsculas).
  final String username;

  /// Curso al que pertenece el estudiante.
  final String courseId;

  /// Saldo de coins del estudiante.
  final int coins;
}
