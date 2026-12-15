import 'player_profile.dart';

/// Dónde se guarda el perfil del estudiante que tiene la sesión activa
/// (RF-12).
abstract interface class ProfileRepository {
  /// El perfil del estudiante. Si es la primera vez, se crea con el saldo
  /// inicial.
  Future<PlayerProfile> load();

  /// El perfil, para mostrarlo siempre actualizado en la interfaz.
  Stream<PlayerProfile> watch();

  /// Marca que ya se le entregó el mazo inicial (RF-11), para no repetirlo.
  Future<void> markStarterDeckGranted();

  /// Suma [delta] al saldo de coins (negativo para gastar) y devuelve el
  /// perfil actualizado. Lanza un [StateError] si el saldo quedaría bajo
  /// cero.
  Future<PlayerProfile> adjustCoins(int delta);
}
