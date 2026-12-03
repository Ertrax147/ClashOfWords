import 'dart:math';

import 'package:game_engine/game_engine.dart';
import 'package:test/test.dart';

import '../fixtures/cards.dart';
import '../fixtures/match_helpers.dart';

/// Creatures de la Class dada, tres distintas: alcanza para elegir 7.
List<Creature> creaturesOf(CardClass cardClass) => [
  for (var i = 1; i <= 3; i++) common('${cardClass.name} $i', cardClass, i),
];

final initialEffects = [loyalty, respect];

/// Items sin Class (sirven a cualquiera) y dos con Class que no es Wild.
final items = [fireAxe, ancientPan, giftOfEternity, flagsJacket, invisibleCoat];

/// Effects sin Class específica (neutros) y dos que apuntan a otras Class.
final effects = [
  huggingHospital,
  uglyTheater,
  orangeStars,
  closetBuilding,
  classroomCleaning,
];

void main() {
  group('starterDeck', () {
    final wildPool = [
      ...creaturesOf(wild),
      ...items,
      ...effects,
      ...initialEffects,
    ];

    test(
      'has 7 creatures, 7 items and 7 effects, and a separate initial effect',
      () {
        final deck = starterDeck(wildPool, Random(1));

        expect(deck.cards, hasLength(21));
        expect(
          deck.cards.whereType<Creature>(),
          hasLength(starterCardsPerType),
        );
        expect(deck.cards.whereType<Item>(), hasLength(starterCardsPerType));
        expect(deck.cards.whereType<Effect>(), hasLength(starterCardsPerType));
        expect(deck.cards.whereType<InitialEffect>(), isEmpty);
        expect(initialEffects, contains(deck.initialEffect));
      },
    );

    test('never has more than 3 copies of a card', () {
      for (var seed = 0; seed < 30; seed++) {
        final deck = starterDeck(wildPool, Random(seed));
        final copies = <String, int>{};
        for (final card in deck.cards) {
          copies[card.id] = (copies[card.id] ?? 0) + 1;
        }
        expect(
          copies.values.every((count) => count <= DeckRules.maxCopies),
          isTrue,
          reason: 'seed $seed',
        );
      }
    });

    test('is a valid deck under the rules of RF-03', () {
      final deck = starterDeck(wildPool, Random(2));

      // 21 cartas están entre el mínimo y el máximo de RF-03.
      expect(
        validateDeck(cards: deck.cards, initialEffect: deck.initialEffect),
        isEmpty,
      );
    });

    test('only has items that suit its creatures', () {
      for (var seed = 0; seed < 30; seed++) {
        final deck = starterDeck(wildPool, Random(seed));
        for (final item in deck.cards.whereType<Item>()) {
          // Wild no coincide con las Class de Flags Jacket ni de Invisible Coat.
          expect(
            [fireAxe, ancientPan, giftOfEternity],
            contains(item),
            reason: 'seed $seed',
          );
        }
      }
    });

    test('only has effects that do not aim at a Class its creatures lack', () {
      for (var seed = 0; seed < 30; seed++) {
        final deck = starterDeck(wildPool, Random(seed));
        for (final effect in deck.cards.whereType<Effect>()) {
          expect(
            [huggingHospital, uglyTheater, orangeStars],
            contains(effect),
            reason: 'seed $seed',
          );
        }
      }
    });

    test('allows an effect aimed at a Class that its creatures have', () {
      // Closet Building apunta a las Creatures Economic.
      final economicPool = [
        ...creaturesOf(economic),
        ...items,
        huggingHospital,
        orangeStars,
        closetBuilding,
        ...initialEffects,
      ];

      final seen = {
        for (var seed = 0; seed < 40; seed++)
          ...starterDeck(economicPool, Random(seed)).cards.whereType<Effect>(),
      };

      expect(seen, contains(closetBuilding));
    });

    test('is the same deck for the same seed', () {
      final one = starterDeck(wildPool, Random(5));
      final two = starterDeck(wildPool, Random(5));

      expect(
        one.cards.map((card) => card.id),
        two.cards.map((card) => card.id),
      );
      expect(one.initialEffect, two.initialEffect);
    });

    test('fails if the pool has no initial effects', () {
      final pool = [...creaturesOf(wild), ...items, ...effects];

      expect(() => starterDeck(pool, Random(1)), throwsArgumentError);
    });

    test('fails if there are not enough different creatures', () {
      // Dos Creatures distintas son 6 copias como máximo: no llegan a 7.
      final pool = [
        ...creaturesOf(wild).take(2),
        ...items,
        ...effects,
        ...initialEffects,
      ];

      expect(() => starterDeck(pool, Random(1)), throwsArgumentError);
    });
  });
}
