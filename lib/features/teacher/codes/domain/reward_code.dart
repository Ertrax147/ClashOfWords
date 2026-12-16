import 'reward_spec.dart';

/// Código de recompensa que el profesor entrega a sus estudiantes (CU-15,
/// RF-07).
class RewardCode {
  /// Crea el código generado.
  const RewardCode({
    required this.id,
    required this.code,
    required this.spec,
    required this.createdAt,
  });

  /// Identificador estable del registro, distinto del código visible.
  final String id;

  /// Código único que el estudiante ingresa para canjear la recompensa.
  final String code;

  /// Recompensa que otorga el código.
  final RewardSpec spec;

  /// Momento en que se generó el código.
  final DateTime createdAt;
}
