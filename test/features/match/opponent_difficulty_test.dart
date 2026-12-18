import 'dart:math';

import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/match/presentation/match_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_engine/game_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardCatalog catalog;

  setUpAll(() async {
    catalog = await AssetCatalogRepository().loadCatalog();
  });

  ProviderContainer containerWithRandom(Random random) {
    final container = ProviderContainer(
      overrides: [matchRandomProvider.overrideWithValue(random)],
    );
    addTearDown(container.dispose);
    return container;
  }

  /// Un mazo humano válido, armado aparte para no gastar el azar de la
  /// partida en él.
  PlayerDeck humanDeck() => starterDeck(catalog.cards, Random(1));

  /// Las cartas que le quedan en el Deck al sistema. Al empezar la partida
  /// todavía no se reveló nada, así que ahí está el mazo completo.
  List<GameCard> systemDeck(ProviderContainer container) => container
      .read(matchControllerProvider)!
      .match
      .area(systemPlayer)
      .deck
      .map((card) => card.card)
      .toList();

  test('Normal starts the match with a system deck built by starterDeck', () {
    for (var seed = 0; seed < 10; seed++) {
      final container = containerWithRandom(Random(seed));
      container
          .read(matchControllerProvider.notifier)
          .startMatch(
            catalog,
            humanDeck: humanDeck(),
            difficulty: OpponentDifficulty.normal,
            shuffle: false,
          );

      final expected = starterDeck(catalog.cards, Random(seed));
      expect(
        systemDeck(container),
        equals(expected.cards),
        reason: 'seed $seed',
      );
      expect(
        container
            .read(matchControllerProvider)!
            .match
            .area(systemPlayer)
            .initialEffect
            .card,
        equals(expected.initialEffect),
        reason: 'seed $seed',
      );
    }
  });

  test('Easy keeps the random system deck', () {
    for (var seed = 0; seed < 10; seed++) {
      final container = containerWithRandom(Random(seed));
      container
          .read(matchControllerProvider.notifier)
          .startMatch(
            catalog,
            humanDeck: humanDeck(),
            difficulty: OpponentDifficulty.easy,
            shuffle: false,
          );

      expect(
        systemDeck(container),
        equals(randomDeck(catalog.cards, Random(seed)).cards),
        reason: 'seed $seed',
      );
    }
  });

  // Contrato de RF-15 sobre el mazo Normal: sus Items son acordes a las Class
  // de sus Creatures. Es una comprobación de contrato sobre la salida
  // observable, no una copia de la regla de armado del motor, que ya se
  // prueba en packages/game_engine/test/ai/starter_deck_test.dart.
  test("a Normal system deck's Items suit its Creatures' Classes", () {
    for (var seed = 0; seed < 20; seed++) {
      final container = containerWithRandom(Random(seed));
      container
          .read(matchControllerProvider.notifier)
          .startMatch(
            catalog,
            difficulty: OpponentDifficulty.normal,
            shuffle: false,
          );

      final cards = systemDeck(container);
      final classes = {
        for (final creature in cards.whereType<Creature>()) creature.cardClass,
      };
      expect(classes, isNotEmpty, reason: 'seed $seed');
      for (final item in cards.whereType<Item>()) {
        expect(
          item.isUniversal || item.classes.any(classes.contains),
          isTrue,
          reason: 'Item ${item.name} does not suit its Creatures, seed $seed',
        );
      }
    }
  });

  test('startMatch without difficulty keeps the easy (random) system deck', () {
    for (var seed = 0; seed < 10; seed++) {
      final container = containerWithRandom(Random(seed));
      container
          .read(matchControllerProvider.notifier)
          .startMatch(catalog, humanDeck: humanDeck(), shuffle: false);

      expect(
        systemDeck(container),
        equals(randomDeck(catalog.cards, Random(seed)).cards),
        reason: 'seed $seed',
      );
    }
  });
}
