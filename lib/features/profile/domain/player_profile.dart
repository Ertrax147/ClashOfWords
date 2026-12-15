/// Saldo inicial de coins al crear un perfil nuevo (ver `CLAUDE.md`).
const initialCoinsBalance = 100;

/// Datos del estudiante que no son de identidad, sino de progreso en la app
/// (RF-12). No incluye datos personales (RNF-05).
class PlayerProfile {
  /// Crea el perfil. [coins] parte en [initialCoinsBalance].
  const PlayerProfile({
    required this.username,
    this.coins = initialCoinsBalance,
    this.starterDeckGranted = false,
  });

  /// Nombre de usuario, el mismo que el de la sesión.
  final String username;

  /// Saldo de coins. Solo el profesor lo aumenta, con códigos (RF-08).
  final int coins;

  /// Si ya se le entregó el mazo inicial (RF-11).
  final bool starterDeckGranted;

  /// Copia el perfil reemplazando los campos que se indiquen.
  PlayerProfile copyWith({int? coins, bool? starterDeckGranted}) =>
      PlayerProfile(
        username: username,
        coins: coins ?? this.coins,
        starterDeckGranted: starterDeckGranted ?? this.starterDeckGranted,
      );
}
