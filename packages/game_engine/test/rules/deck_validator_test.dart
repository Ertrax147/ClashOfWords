import 'package:game_engine/game_engine.dart';
import 'package:test/test.dart';

import '../fixtures/cards.dart';
import '../fixtures/match_helpers.dart';

/// [count] Creatures distintas.
List<GameCard> distinct(int count) => [
  for (var i = 0; i < count; i++) common('Creature $i', wild, 1),
];

void main() {
  group('validateDeck', () {
    test('accepts 20 to 25 cards with an initial effect', () {
      for (final size in [20, 22, 25]) {
        expect(
          validateDeck(cards: distinct(size), initialEffect: loyalty),
          isEmpty,
          reason: '$size cards',
        );
      }
    });

    test('a card disabled by the teacher makes the deck invalid '
        '(CARD_INACTIVE)', () {
      final cards = distinct(20);
      final issues = validateDeck(
        cards: cards,
        initialEffect: loyalty,
        inactiveCardIds: {cards[3].id},
      );

      expect(issues.single, isA<InactiveCard>());
      expect((issues.single as InactiveCard).card, cards[3]);
      expect(InactiveCard.code, 'CARD_INACTIVE');
    });

    test('a disabled Initial Effect also makes the deck invalid', () {
      final issues = validateDeck(
        cards: distinct(20),
        initialEffect: loyalty,
        inactiveCardIds: {loyalty.id},
      );

      expect((issues.single as InactiveCard).card, loyalty);
    });

    test('a disabled card is reported once, however many copies', () {
      final cards = [
        for (var i = 0; i < 3; i++) meditatingBrush,
        ...distinct(18),
      ];
      final issues = validateDeck(
        cards: cards,
        initialEffect: loyalty,
        inactiveCardIds: {meditatingBrush.id},
      );

      expect(issues.whereType<InactiveCard>(), hasLength(1));
    });

    test('reports too few cards and how many are missing', () {
      final issues = validateDeck(cards: distinct(17), initialEffect: loyalty);

      expect(issues.single, isA<TooFewCards>());
      final tooFew = issues.single as TooFewCards;
      expect(tooFew.count, 17);
      expect(tooFew.missing, DeckRules.minCards - 17);
    });

    test('reports too many cards and how many are left over', () {
      final issues = validateDeck(cards: distinct(27), initialEffect: loyalty);

      final tooMany = issues.single as TooManyCards;
      expect(tooMany.count, 27);
      expect(tooMany.excess, 2);
    });

    test('allows up to 3 copies of a card, but not 4', () {
      final threeCopies = [
        for (var i = 0; i < 3; i++) meditatingBrush,
        ...distinct(18),
      ];
      expect(validateDeck(cards: threeCopies, initialEffect: loyalty), isEmpty);

      final fourCopies = [
        for (var i = 0; i < 4; i++) meditatingBrush,
        ...distinct(17),
      ];
      final issues = validateDeck(cards: fourCopies, initialEffect: loyalty);
      final tooMany = issues.single as TooManyCopies;
      expect(tooMany.card, meditatingBrush);
      expect(tooMany.copies, 4);
    });

    test('counts the copies by card id, not by object', () {
      // Cuatro objetos distintos de la misma carta son 4 copias.
      final cards = [
        for (var i = 0; i < 4; i++) common('Same card', wild, 1),
        ...distinct(17),
      ];

      final issues = validateDeck(cards: cards, initialEffect: loyalty);

      expect(issues.single, isA<TooManyCopies>());
    });

    test('reports a missing initial effect', () {
      final issues = validateDeck(cards: distinct(20), initialEffect: null);

      expect(issues.single, isA<MissingInitialEffect>());
    });

    test('lists every problem in the order they are explained', () {
      final cards = [
        for (var i = 0; i < 4; i++) meditatingBrush,
        ...distinct(23),
      ];

      final issues = validateDeck(cards: cards, initialEffect: null);

      expect(issues.map((issue) => issue.runtimeType), [
        TooManyCards,
        TooManyCopies,
        MissingInitialEffect,
      ]);
    });

    test('an empty deck lacks cards and the initial effect', () {
      final issues = validateDeck(cards: const [], initialEffect: null);

      expect(issues.map((issue) => issue.runtimeType), [
        TooFewCards,
        MissingInitialEffect,
      ]);
    });
  });
}
