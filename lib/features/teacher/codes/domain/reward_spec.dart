/// Tipo de recompensa que entrega un código de canje (CU-15, RF-07).
enum RewardKind {
  /// Suma coins al saldo del estudiante.
  coins,

  /// Entrega un sobre de cartas.
  envelope,
}

/// Recompensa que configura el profesor al generar un código (CU-15, RF-07).
class RewardSpec {
  /// Crea la recompensa.
  const RewardSpec({
    required this.kind,
    required this.amount,
    required this.maxRedemptions,
  });

  /// Qué entrega el código: coins o un sobre.
  final RewardKind kind;

  /// Cantidad de coins para [RewardKind.coins] o de sobres para
  /// [RewardKind.envelope]. Siempre mayor que cero.
  final int amount;

  /// Cuántas cuentas distintas pueden canjear el código (CU-15, paso 4).
  ///
  /// Debe ser mayor que cero: si no, el repositorio rechaza la creación con
  /// `VALIDATION_ERROR` (CU-15, flujo alternativo 5a).
  final int maxRedemptions;
}
