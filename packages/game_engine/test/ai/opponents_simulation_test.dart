import 'dart:math';

import 'package:game_engine/game_engine.dart';
import 'package:test/test.dart';

import '../fixtures/card_pool.dart';
import '../fixtures/cards.dart';
import 'opponent_helpers.dart';

void main() {
  test('200 matches of Easy against Normal with the 16 Initial Effects always '
      'end and never lose or duplicate cards', () {
    const kinds = InitialEffectKind.values;
    for (var seed = 0; seed < 200; seed++) {
      final random = Random(seed);
      final oneDeck = randomDeck(cardPool, random);
      final twoDeck = randomDeck(cardPool, random);
      // Los dos rivales tienen siempre una activa distinta y, entre las dos
      // fórmulas, las 16 aparecen en los dos lados.
      final match = GameMatch(
        playerOne: PlayerDeck(
          cards: oneDeck.cards,
          initialEffect: initialEffectOf(kinds[seed % kinds.length]),
        ),
        playerTwo: PlayerDeck(
          cards: twoDeck.cards,
          initialEffect: initialEffectOf(kinds[(seed * 5 + 7) % kinds.length]),
        ),
        random: random,
      );
      final opponents = <Player, SystemOpponent>{
        Player.one: const EasyOpponent(Player.one),
        Player.two: const NormalOpponent(Player.two),
      };

      var rounds = 0;
      while (match.phase != MatchPhase.finished) {
        expect(rounds++, lessThan(400), reason: 'seed $seed never ends');
        match.revealCreatures();
        for (final player in Player.values) {
          if (match.phase == MatchPhase.play) {
            opponents[player]!.playTurn(match);
          }
        }
        if (match.phase == MatchPhase.play) match.resolveClash();
        decideCommitment(match, opponents);
      }

      final one = allCardsOf(match, Player.one);
      final two = allCardsOf(match, Player.two);
      expect(
        one,
        hasLength(oneDeck.cards.length),
        reason: 'seed $seed: player one lost or gained cards',
      );
      expect(
        two,
        hasLength(twoDeck.cards.length),
        reason: 'seed $seed: player two lost or gained cards',
      );
      final ids = [
        for (final card in [...one, ...two]) card.id,
      ];
      expect(
        ids.toSet(),
        hasLength(ids.length),
        reason: 'seed $seed: a card is in two places at once',
      );
    }
  });
}
