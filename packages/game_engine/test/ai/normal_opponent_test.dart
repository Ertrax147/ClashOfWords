import 'package:game_engine/game_engine.dart';
import 'package:test/test.dart';

import '../fixtures/cards.dart';
import '../fixtures/match_helpers.dart';

/// La jugada de usar la activa entre [plays], que debe ser la única.
UsedInitialEffect usedPlay(List<OpponentPlay> plays) =>
    plays.whereType<UsedInitialEffect>().single;

/// Partida con el sistema en el jugador dos y [two] como su Deck.
GameMatch normalMatch(
  List<GameCard> one,
  List<GameCard> two,
  InitialEffectKind kind,
) => matchOf(one, two, twoEffect: initialEffectOf(kind));

void main() {
  group('NormalOpponent Recycle', () {
    test('brings back the creature with more Power', () {
      final match = normalMatch(
        [
          for (final name in ['R1', 'R2', 'R3', 'R4']) common(name, warrior, 1),
        ],
        [
          common('Big', wild, 9),
          common('Mid', wild, 5),
          common('Last', wild, 1),
        ],
        InitialEffectKind.recycle,
      );
      // Big y Mid ganan y se agotan: los dos van a su Discard Stack.
      playClash(match);
      match.revealCreatures();
      match.resolveClash();
      match.revealCreatures();

      final plays = const NormalOpponent(Player.two).playTurn(match);

      final choice = usedPlay(plays).choice as CardChoice;
      expect(choice.card.card.name, 'Big');
      expect(names(match.area(Player.two).discardStack), ['Mid']);
      expect(match.hasUsedActive(Player.two), isTrue);
    });
  });

  group('NormalOpponent Responsibility', () {
    test('brings back the item that fits more creatures of its deck', () {
      final match = normalMatch(
        [
          for (final name in ['R1', 'R2', 'R3', 'R4']) common(name, warrior, 1),
        ],
        [
          flagsJacket,
          common('Bag', traveler, 1),
          invisibleCoat,
          common('Wizard', magical, 1),
          common('T1', traveler, 1),
          common('T2', traveler, 1),
          common('T3', traveler, 1),
          common('M2', magical, 1),
          common('Tail', magical, 1),
        ],
        InitialEffectKind.responsibility,
      )..revealCreatures();

      // Las dos primeras Creatures ganan con un Item y dejan las dos cartas en
      // el Discard Stack. Se equipa a mano para llegar al tercer turno con los
      // dos Items disponibles.
      match.equipItem(Player.two, itemInHand(match, Player.two));
      match.resolveClash();
      match.revealCreatures();
      match.equipItem(Player.two, itemInHand(match, Player.two));
      match.resolveClash();
      match.revealCreatures();

      final plays = const NormalOpponent(Player.two).playTurn(match);

      // Flags Jacket calza con T1, T2 y T3; Invisible Coat, con M2 y Tail.
      final choice = usedPlay(plays).choice as CardChoice;
      expect(choice.card.card.name, 'Flags Jacket');
      expect(match.hasUsedActive(Player.two), isTrue);
    });
  });

  group('NormalOpponent Leadership', () {
    test('uses it when the creature has an item and is winning', () {
      final match = normalMatch(
        [
          for (final name in ['R1', 'R2', 'R3']) common(name, warrior, 1),
        ],
        [flagsJacket, common('Bag', traveler, 1), common('Second', wild, 1)],
        InitialEffectKind.leadership,
      )..revealCreatures();

      final plays = const NormalOpponent(Player.two).playTurn(match);

      expect(plays, [isA<EquippedItem>(), isA<UsedInitialEffect>()]);
      expect(
        match.area(Player.two).creatureInPlay!.remaining,
        ClashDuration(3),
      );
    });

    test('does not use it when the creature has no item', () {
      final match = normalMatch(
        [common('R1', warrior, 1), common('R2', warrior, 1)],
        [common('Big', wild, 9), common('Second', wild, 1)],
        InitialEffectKind.leadership,
      )..revealCreatures();

      expect(const NormalOpponent(Player.two).playTurn(match), isEmpty);
      expect(match.hasUsedActive(Player.two), isFalse);
    });

    test('does not use it when it is losing the clash', () {
      final match = normalMatch(
        [spearStatue, common('R2', warrior, 1)],
        [flagsJacket, common('Bag', traveler, 1), common('Second', wild, 1)],
        InitialEffectKind.leadership,
      )..revealCreatures();

      final plays = const NormalOpponent(Player.two).playTurn(match);

      expect(plays.single, isA<EquippedItem>());
      expect(match.hasUsedActive(Player.two), isFalse);
    });
  });

  group('NormalOpponent Kindness', () {
    test('uses it as soon as it can', () {
      final match = normalMatch(
        [
          common('Wolf', wild, 5),
          common('Rock', warrior, 1),
          common('Stone', warrior, 1),
        ],
        [common('Pup', wild, 1), common('Pup 2', wild, 1)],
        InitialEffectKind.kindness,
      )..revealCreatures();

      final plays = const NormalOpponent(Player.two).playTurn(match);

      expect(usedPlay(plays).kind, InitialEffectKind.kindness);
      expect(names(match.area(Player.two).trophyStack), ['Rock']);
    });

    test('does not use it if the rival deck has one card and it is not '
        'winning on trophies', () {
      final match = normalMatch(
        [common('Wolf', wild, 5), common('Rock', warrior, 1)],
        [common('Pup', wild, 1), common('Pup 2', wild, 1)],
        InitialEffectKind.kindness,
      )..revealCreatures();

      expect(const NormalOpponent(Player.two).playTurn(match), isEmpty);
      expect(match.hasUsedActive(Player.two), isFalse);
    });
  });

  group('NormalOpponent Loyalty', () {
    test('takes back the creature of its trophy stack worth more trophies', () {
      final match = normalMatch(
        [
          spearStatue,
          common('Big', warrior, 5),
          common('R3', warrior, 1),
          common('R4', warrior, 1),
        ],
        [
          flagsJacket,
          common('Bag', traveler, 1),
          common('Pup', wild, 1),
          common('Third', wild, 1),
        ],
        InitialEffectKind.loyalty,
      )..revealCreatures();
      const normal = NormalOpponent(Player.two);
      // Turno uno: equipa Flags Jacket y su Creature pierde con el Item.
      normal.playTurn(match);
      match.resolveClash();
      match.revealCreatures();
      // Turno dos: no tiene cartas que jugar, así que solo se resuelve.
      match.resolveClash();
      match.revealCreatures();
      expect(names(match.area(Player.one).trophyStack), [
        'Bag',
        'Flags Jacket',
        'Pup',
      ]);

      final plays = normal.playTurn(match);

      // Bag vale dos trofeos (ella y su Item); Pup, uno.
      final choice = usedPlay(plays).choice as CardChoice;
      expect(choice.card.card.name, 'Bag');
      expect(names(match.area(Player.two).discardStack), [
        'Bag',
        'Flags Jacket',
      ]);
      expect(names(match.area(Player.one).trophyStack), ['Pup']);
    });
  });

  group('NormalOpponent Honesty', () {
    test('puts its strongest creature on top and the rival weakest on top', () {
      final match = normalMatch(
        [
          common('Wolf', warrior, 5),
          common('B', warrior, 3),
          common('A', warrior, 1),
          common('C', warrior, 2),
        ],
        [
          common('Pup', wild, 1),
          common('W1', wild, 1),
          common('W2', wild, 2),
          common('Strong', wild, 9),
        ],
        InitialEffectKind.honesty,
      )..revealCreatures();

      final plays = const NormalOpponent(Player.two).playTurn(match);

      expect(usedPlay(plays).kind, InitialEffectKind.honesty);
      expect(names(match.area(Player.two).deck), ['Strong', 'W1', 'W2']);
      expect(names(match.area(Player.one).deck), ['A', 'B', 'C']);
    });

    test('does not use it after the first clash', () {
      final match = normalMatch(
        [
          common('Wolf', warrior, 5),
          common('B', warrior, 3),
          common('A', warrior, 1),
          common('C', warrior, 2),
        ],
        [
          common('Pup', wild, 1),
          common('W1', wild, 1),
          common('W2', wild, 2),
          common('Strong', wild, 9),
        ],
        InitialEffectKind.honesty,
      )..revealCreatures();
      // Se saltea el primer turno a propósito.
      match.resolveClash();
      match.revealCreatures();

      expect(const NormalOpponent(Player.two).playTurn(match), isEmpty);
      expect(match.hasUsedActive(Player.two), isFalse);
    });
  });

  group('NormalOpponent Creativity', () {
    test('plays the deck creature that wins by more, before equipping', () {
      final match = normalMatch(
        [common('Big', warrior, 5), common('R2', warrior, 1)],
        [
          ancientPan,
          common('Pup', wild, 1),
          common('Strong', wild, 9),
          common('Mid', wild, 5),
          common('Extra', wild, 1),
        ],
        InitialEffectKind.creativity,
      )..revealCreatures();

      final plays = const NormalOpponent(Player.two).playTurn(match);

      expect(plays, [isA<UsedInitialEffect>(), isA<EquippedItem>()]);
      final choice = (plays.first as UsedInitialEffect).choice as CardChoice;
      expect(choice.card.card.name, 'Strong');
      expect(
        match.area(Player.two).creatureInPlay!.creature.card.name,
        'Strong',
      );
      // El Item se equipa a la Creature nueva, no a la que se reemplazó.
      expect(names(match.area(Player.two).discardStack), ['Pup']);
      expect(match.area(Player.two).creatureInPlay!.items, hasLength(1));
    });

    test('does not use it while winning the clash', () {
      final match = normalMatch(
        [common('R1', warrior, 1), common('R2', warrior, 1)],
        [
          common('Big', wild, 9),
          common('Mid', wild, 5),
          common('Extra', wild, 1),
        ],
        InitialEffectKind.creativity,
      )..revealCreatures();

      expect(const NormalOpponent(Player.two).playTurn(match), isEmpty);
      expect(match.hasUsedActive(Player.two), isFalse);
    });

    test('does not use it if no creature of its deck would win', () {
      final match = normalMatch(
        [common('Big', warrior, 5), common('R2', warrior, 1)],
        [
          common('Pup', wild, 1),
          common('Weak 1', wild, 1),
          common('Weak 2', wild, 2),
        ],
        InitialEffectKind.creativity,
      )..revealCreatures();

      expect(const NormalOpponent(Player.two).playTurn(match), isEmpty);
      expect(match.hasUsedActive(Player.two), isFalse);
    });
  });

  group('NormalOpponent Generosity', () {
    test('takes an item it can use and plays it in the same turn', () {
      final match = normalMatch(
        [flagsJacket, common('Wolf', wild, 5), common('Stone', warrior, 1)],
        [
          common('Bag', traveler, 1),
          common('Second', wild, 1),
          common('Third', wild, 1),
        ],
        InitialEffectKind.generosity,
      )..revealCreatures();

      final plays = const NormalOpponent(Player.two).playTurn(match);

      expect(plays, [isA<UsedInitialEffect>(), isA<EquippedItem>()]);
      expect(match.area(Player.one).hand, isEmpty);
      expect(match.statsOf(Player.two)!.power, 5);
    });
  });

  group('NormalOpponent Commitment', () {
    test('uses it when losing costs two trophies or more', () {
      final match = normalMatch(
        [spearStatue, common('R2', warrior, 1)],
        [
          flagsJacket,
          common('Bag', traveler, 1),
          common('Second', wild, 1),
          common('Third', wild, 1),
          common('Fourth', wild, 1),
        ],
        InitialEffectKind.commitment,
      )..revealCreatures();
      const normal = NormalOpponent(Player.two);
      normal.playTurn(match);
      match.resolveClash();
      expect(match.phase, MatchPhase.afterClash);

      final choice = normal.commitmentChoice(match)!;
      match.useInitialEffect(Player.two, choice);

      expect(
        match.lastClashResult,
        const ClashWin(ClashSide.second, WinReason.commitment),
      );
      expect(match.phase, MatchPhase.reveal);
    });

    test('declines it when it costs one trophy and the deck is not short', () {
      final match = normalMatch(
        [common('Big', warrior, 5), common('R2', warrior, 1)],
        [
          common('Pup', wild, 1),
          common('Second', wild, 1),
          common('Third', wild, 1),
          common('Fourth', wild, 1),
        ],
        InitialEffectKind.commitment,
      )..revealCreatures();
      match.resolveClash();
      expect(match.phase, MatchPhase.afterClash);

      expect(const NormalOpponent(Player.two).commitmentChoice(match), isNull);

      match.declineCommitment();
      expect(names(match.area(Player.one).trophyStack), ['Pup']);
    });

    test('uses it when the deck is short, even if the loss is cheap', () {
      final match = normalMatch(
        [common('Big', warrior, 5), common('R2', warrior, 1)],
        [common('Pup', wild, 1), common('Second', wild, 1)],
        InitialEffectKind.commitment,
      )..revealCreatures();
      match.resolveClash();
      // Al jugador dos le queda una carta en el Deck.
      expect(match.area(Player.two).deck, hasLength(1));

      expect(
        const NormalOpponent(Player.two).commitmentChoice(match),
        isNotNull,
      );
    });
  });

  test(
    'NormalOpponent never makes an invalid play with any Initial Effect',
    () {
      for (final kind in InitialEffectKind.values) {
        final match = matchOf(
          [common('Wolf', wild, 5), common('Rock', warrior, 1)],
          [common('Pup', wild, 1), flagsJacket, common('Pup 2', wild, 1)],
          oneEffect: initialEffectOf(kind),
          twoEffect: initialEffectOf(kind),
        )..revealCreatures();

        expect(
          () => const NormalOpponent(Player.two).playTurn(match),
          returnsNormally,
          reason: kind.name,
        );
        expect(
          const NormalOpponent(Player.two).commitmentChoice(match),
          isNull,
          reason: '${kind.name} decided Commitment during the play phase',
        );
      }
    },
  );
}
