import 'dart:math';

import 'package:game_engine/game_engine.dart';

/// Cartas que trae un sobre (RF-12).
const packSize = 3;

/// Probabilidad de cada [Rarity] al sacar una carta de un sobre (RF-12).
///
/// Los pesos no tienen por qué sumar 1: se normalizan al sortear. Una Rarity
/// sin peso nunca sale.
class PackOdds {
  /// Crea las probabilidades con los [weights] dados.
  const PackOdds(this.weights);

  /// Probabilidades por defecto: Common 50 %, Uncommon 25 %, Rare 15 %,
  /// Epic 8 %, Legendary 2 %.
  static const standard = PackOdds({
    Rarity.common: 0.50,
    Rarity.uncommon: 0.25,
    Rarity.rare: 0.15,
    Rarity.epic: 0.08,
    Rarity.legendary: 0.02,
  });

  /// Peso de cada Rarity.
  final Map<Rarity, double> weights;

  /// Sortea una Rarity entre [available], con el peso de cada una.
  ///
  /// Las Rarity de [available] sin peso, o con peso 0, no salen. Lanza un
  /// [StateError] si ninguna de [available] tiene peso.
  Rarity pick(Random random, Set<Rarity> available) {
    final candidates = [
      for (final rarity in Rarity.values)
        if (available.contains(rarity) && (weights[rarity] ?? 0) > 0) rarity,
    ];
    if (candidates.isEmpty) {
      throw StateError('No available rarity has a pack probability');
    }
    final total = candidates.fold(0.0, (sum, r) => sum + weights[r]!);
    var roll = random.nextDouble() * total;
    for (final rarity in candidates) {
      roll -= weights[rarity]!;
      if (roll < 0) return rarity;
    }
    return candidates.last;
  }
}
