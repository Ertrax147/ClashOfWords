import 'package:game_engine/game_engine.dart';
import 'package:test/test.dart';

import '../fixtures/cards.dart';
import '../fixtures/match_helpers.dart';

/// La jugada de usar la activa entre [plays], que debe ser la única.
UsedInitialEffect usedPlay(List<OpponentPlay> plays) =>
    plays.whereType<UsedInitialEffect>().single;

void main() {
  group('EasyOpponent active ability', () {
    test('uses Leadership as soon as it can, and only once', () {
      final match = matchOf(
        [common('Rock', warrior, 1), common('Stone', warrior, 1)],
        [common('Pup', wild, 1), common('Pup 2', wild, 1)],
        twoEffect: initialEffectOf(InitialEffectKind.leadership),
      )..revealCreatures();

      final plays = const EasyOpponent(Player.two).playTurn(match);

      final used = usedPlay(plays);
      expect(used.kind, InitialEffectKind.leadership);
      expect(used.choice, isA<NoChoice>());
      expect(
        match.area(Player.two).creatureInPlay!.remaining,
        ClashDuration(3),
      );
      expect(match.hasUsedActive(Player.two), isTrue);
      expect(const EasyOpponent(Player.two).playTurn(match), isEmpty);
    });

    test('uses Kindness as soon as it can', () {
      final match = matchOf(
        [
          common('Wolf', wild, 5),
          common('Rock', warrior, 1),
          common('Stone', warrior, 1),
        ],
        [common('Pup', wild, 1), common('Pup 2', wild, 1)],
        twoEffect: initialEffectOf(InitialEffectKind.kindness),
      )..revealCreatures();

      final plays = const EasyOpponent(Player.two).playTurn(match);

      expect(usedPlay(plays).kind, InitialEffectKind.kindness);
      expect(names(match.area(Player.two).trophyStack), ['Rock']);
      expect(match.hasUsedActive(Player.two), isTrue);
    });

    test('uses Recycle on the first creature of its discard stack', () {
      final match = matchOf(
        [
          common('Rock', warrior, 1),
          common('Stone', warrior, 1),
          common('Pebble', warrior, 1),
        ],
        [common('Big', wild, 5), common('Pup', wild, 1)],
        twoEffect: initialEffectOf(InitialEffectKind.recycle),
      );
      // Big gana el Clash y se agota: va al Discard Stack del jugador dos.
      playClash(match);
      match.revealCreatures();

      final plays = const EasyOpponent(Player.two).playTurn(match);

      final choice = usedPlay(plays).choice as CardChoice;
      expect(choice.card.card.name, 'Big');
      expect(names(match.area(Player.two).discardStack), isEmpty);
      expect(names(match.area(Player.two).deck), ['Big']);
    });

    test('uses Responsibility on the first item of its discard stack', () {
      final match = matchOf(
        [
          common('Rock', warrior, 1),
          common('Stone', warrior, 1),
          common('Pebble', warrior, 1),
        ],
        [flagsJacket, common('Bag', traveler, 1), common('Pup', wild, 1)],
        twoEffect: initialEffectOf(InitialEffectKind.responsibility),
      )..revealCreatures();

      // Turno uno: equipa Flags Jacket y gana; las dos cartas van al Discard.
      final first = const EasyOpponent(Player.two).playTurn(match);
      expect(first.single, isA<EquippedItem>());
      match.resolveClash();
      match.revealCreatures();

      final plays = const EasyOpponent(Player.two).playTurn(match);

      final choice = usedPlay(plays).choice as CardChoice;
      expect(choice.card.card.name, 'Flags Jacket');
      expect(names(match.area(Player.two).discardStack), ['Bag']);
      expect(names(match.area(Player.two).deck), ['Flags Jacket']);
    });

    test('uses Loyalty on the first creature the rival took', () {
      final match = matchOf(
        [common('Big', warrior, 5), common('Big 2', warrior, 5)],
        [common('Pup', wild, 1), common('Second', wild, 1)],
        twoEffect: initialEffectOf(InitialEffectKind.loyalty),
      );
      // Big vence a Pup: Pup queda en el Trophy Stack del jugador uno.
      playClash(match);
      match.revealCreatures();

      final plays = const EasyOpponent(Player.two).playTurn(match);

      final choice = usedPlay(plays).choice as CardChoice;
      expect(choice.card.card.name, 'Pup');
      expect(match.area(Player.one).trophyStack, isEmpty);
      expect(names(match.area(Player.two).discardStack), ['Pup']);
    });

    test('uses Honesty without changing the order of the decks', () {
      final match = matchOf(
        [
          common('Wolf', wild, 5),
          common('A', wild, 1),
          common('B', wild, 1),
          common('C', wild, 1),
        ],
        [
          common('Pup', wild, 1),
          common('X', wild, 1),
          common('Y', wild, 1),
          common('Z', wild, 1),
        ],
        twoEffect: initialEffectOf(InitialEffectKind.honesty),
      )..revealCreatures();

      final plays = const EasyOpponent(Player.two).playTurn(match);

      expect(usedPlay(plays).choice, isA<ReorderChoice>());
      expect(names(match.area(Player.two).deck), ['X', 'Y', 'Z']);
      expect(names(match.area(Player.one).deck), ['A', 'B', 'C']);
      expect(match.hasUsedActive(Player.two), isTrue);
    });

    test('uses Creativity on the first creature of its deck', () {
      final match = matchOf(
        [common('Rock', warrior, 3), common('Stone', warrior, 1)],
        [
          common('Pup', wild, 1),
          common('Wolf', wild, 5),
          common('Third', wild, 2),
        ],
        twoEffect: initialEffectOf(InitialEffectKind.creativity),
      )..revealCreatures();

      final plays = const EasyOpponent(Player.two).playTurn(match);

      final choice = usedPlay(plays).choice as CardChoice;
      expect(choice.card.card.name, 'Wolf');
      expect(match.area(Player.two).creatureInPlay!.creature.card.name, 'Wolf');
      expect(names(match.area(Player.two).discardStack), ['Pup']);
    });

    test('uses Generosity to take the first card of the rival hand', () {
      final match = matchOf(
        [flagsJacket, common('Wolf', wild, 5), common('Stone', warrior, 1)],
        [common('Pup', wild, 1), common('Second', wild, 1)],
        twoEffect: initialEffectOf(InitialEffectKind.generosity),
      )..revealCreatures();

      final plays = const EasyOpponent(Player.two).playTurn(match);

      final choice = usedPlay(plays).choice as CardChoice;
      expect(choice.card.card.name, 'Flags Jacket');
      expect(match.area(Player.one).hand, isEmpty);
      expect(names(match.area(Player.two).hand), ['Flags Jacket']);
      // Sigue siendo del rival: no puede equiparla a su Creature Wild.
      expect(choice.card.owner, Player.one);
    });

    test('copies the active ability of the rival with Empathy', () {
      final match = matchOf(
        [
          common('Wolf', wild, 5),
          common('Rock', warrior, 1),
          common('Stone', warrior, 1),
        ],
        [common('Pup', wild, 1), common('Pup 2', wild, 1)],
        oneEffect: initialEffectOf(InitialEffectKind.kindness),
        twoEffect: initialEffectOf(InitialEffectKind.empathy),
      )..revealCreatures();

      final plays = const EasyOpponent(Player.two).playTurn(match);

      expect(usedPlay(plays).kind, InitialEffectKind.kindness);
      expect(names(match.area(Player.two).trophyStack), ['Rock']);
    });

    test('never makes an invalid play with any Initial Effect', () {
      for (final kind in InitialEffectKind.values) {
        final match = matchOf(
          [common('Wolf', wild, 5), common('Rock', warrior, 1)],
          [common('Pup', wild, 1), flagsJacket, common('Pup 2', wild, 1)],
          oneEffect: initialEffectOf(kind),
          twoEffect: initialEffectOf(kind),
        )..revealCreatures();

        expect(
          () => const EasyOpponent(Player.two).playTurn(match),
          returnsNormally,
          reason: kind.name,
        );
      }
    });
  });

  group('EasyOpponent Commitment', () {
    test('uses it on the first lost clash, even with nothing to move', () {
      final match = matchOf(
        [common('Big', warrior, 5), common('Big 2', warrior, 5)],
        [common('Pup', wild, 1), common('Pup 2', wild, 1)],
        twoEffect: initialEffectOf(InitialEffectKind.commitment),
      )..revealCreatures();
      match.resolveClash();
      expect(match.phase, MatchPhase.afterClash);

      final choice = const EasyOpponent(Player.two).commitmentChoice(match)!;
      match.useInitialEffect(Player.two, choice);

      expect(
        match.lastClashResult,
        const ClashWin(ClashSide.second, WinReason.commitment),
      );
      expect(match.phase, MatchPhase.reveal);
      expect(match.hasUsedActive(Player.two), isTrue);
    });

    test('does not use it during the play phase', () {
      final match = matchOf(
        [common('Big', warrior, 5), common('Big 2', warrior, 5)],
        [common('Pup', wild, 1), common('Pup 2', wild, 1)],
        twoEffect: initialEffectOf(InitialEffectKind.commitment),
      )..revealCreatures();

      expect(const EasyOpponent(Player.two).playTurn(match), isEmpty);
      expect(match.hasUsedActive(Player.two), isFalse);
    });
  });
}
