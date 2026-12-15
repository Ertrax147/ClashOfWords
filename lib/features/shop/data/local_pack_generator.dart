import 'dart:math';

import 'package:game_engine/game_engine.dart';

import '../domain/pack_odds.dart';

/// Arma sobres al azar con las cartas activas del catálogo (RF-12).
///
/// Dart puro: no depende de Flutter ni del almacenamiento. Elige primero la
/// Rarity según [odds] y luego una carta de esa Rarity, con la misma
/// probabilidad para todas. Los Initial Effects no tienen Rarity, así que no
/// salen en los sobres.
class LocalPackGenerator {
  /// Crea el generador con las [activeCards] de las que se puede sacar.
  ///
  /// Las cartas que se pasen deben estar activas: quien llama las filtra.
  LocalPackGenerator({
    required List<GameCard> activeCards,
    this.odds = PackOdds.standard,
    Random? random,
  }) : random = random ?? Random() {
    for (final card in activeCards) {
      final rarity = _rarityOf(card);
      if (rarity != null) _byRarity.putIfAbsent(rarity, () => []).add(card.id);
    }
    if (_byRarity.isEmpty) {
      throw ArgumentError('There are no active cards to make packs from');
    }
  }

  /// Probabilidades por Rarity.
  final PackOdds odds;

  /// Generador de números al azar.
  final Random random;

  final Map<Rarity, List<String>> _byRarity = {};

  /// Ids de las [packSize] cartas de un sobre nuevo. Pueden repetirse.
  ///
  /// Si no hay cartas activas de una Rarity, esa Rarity no sale y las demás
  /// se reparten su probabilidad.
  List<String> openPack() {
    final available = _byRarity.keys.toSet();
    return [
      for (var i = 0; i < packSize; i++)
        () {
          final pool = _byRarity[odds.pick(random, available)]!;
          return pool[random.nextInt(pool.length)];
        }(),
    ];
  }

  static Rarity? _rarityOf(GameCard card) => switch (card) {
    Creature(:final rarity) => rarity,
    Item(:final rarity) => rarity,
    Effect(:final rarity) => rarity,
    InitialEffect() => null,
  };
}
