import 'package:game_engine/game_engine.dart';
import 'package:test/test.dart';

import '../fixtures/cards.dart';
import '../fixtures/match_helpers.dart';

void main() {
  group('ranOutOfCards', () {
    test('is empty while the match goes on', () {
      final match = matchOf(
        [common('Wolf', wild, 5), common('Pup', wild, 1)],
        [common('Rock', warrior, 1), common('Stone', warrior, 1)],
      );

      playClash(match);

      expect(match.phase, MatchPhase.reveal);
      expect(match.ranOutOfCards, isEmpty);
    });

    test('names the player who could not reveal a creature', () {
      // Wolf gana y se va al Discard Stack: el jugador uno ya no tiene
      // cartas, pero el dos todavía tiene a Stone.
      final match = matchOf(
        [common('Wolf', wild, 5)],
        [common('Rock', warrior, 1), common('Stone', warrior, 1)],
      );
      playClash(match);

      match.revealCreatures();

      expect(match.phase, MatchPhase.finished);
      expect(match.ranOutOfCards, {Player.one});
    });

    test('names both players when neither has cards left', () {
      final match = matchOf(
        [common('Wolf', wild, 5)],
        [common('Rock', warrior, 1)],
      );
      playClash(match);

      match.revealCreatures();

      expect(match.phase, MatchPhase.finished);
      expect(match.ranOutOfCards, {Player.one, Player.two});
    });

    test('also counts a player left without cards by a revealing effect', () {
      // Ugly Theater saca a la Creature Artist del rival y obliga a revelar
      // otra; si no hay más cartas, el rival se queda sin cartas.
      final match = matchOf(
        [relaxingMarkers],
        [uglyTheater, common('Rock', warrior, 1)],
      )..revealCreatures();
      match.playEffect(
        Player.two,
        match.area(Player.two).hand.single as MatchCard<Effect>,
      );

      expect(match.phase, MatchPhase.finished);
      expect(match.ranOutOfCards, {Player.one});
    });

    test('cannot be changed from outside', () {
      final match = matchOf(
        [common('Wolf', wild, 5)],
        [common('Rock', warrior, 1)],
      );
      playClash(match);
      match.revealCreatures();

      expect(() => match.ranOutOfCards.add(Player.one), throwsUnsupportedError);
    });
  });
}
