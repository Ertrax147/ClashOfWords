import 'dart:math';

import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/versus/domain/card_trade.dart';
import 'package:clash_of_words/features/versus/domain/match_fingerprint.dart';
import 'package:clash_of_words/features/versus/domain/versus_action.dart';
import 'package:clash_of_words/features/versus/domain/versus_message.dart';
import 'package:clash_of_words/features/versus/domain/versus_transport.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_engine/game_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardCatalog catalog;

  setUpAll(() async {
    catalog = await AssetCatalogRepository().loadCatalog();
  });

  VersusMessage roundTrip(VersusMessage message) =>
      VersusMessage.decode(message.encode());

  group('messages (RF-17)', () {
    test('every action survives the JSON round trip', () {
      const actions = <VersusAction>[
        RevealAction(Player.one),
        PlayCardAction(Player.two, 17),
        UseInitialEffectAction(Player.one, NoChoiceData()),
        UseInitialEffectAction(Player.two, CardChoiceData(4)),
        UseInitialEffectAction(
          Player.one,
          ReorderChoiceData(own: [3, 1, 2], enemy: [30, 31]),
        ),
        ReadyAction(Player.two),
        ClashAction(Player.one),
        DeclineCommitmentAction(Player.two),
      ];
      for (final action in actions) {
        final copy = roundTrip(IntentMessage(action)) as IntentMessage;
        expect(copy.action, action);
      }
    });

    test('start, applied and trade messages keep their fields', () {
      const deck = DeckOffer(cardIds: ['a', 'b', 'b'], initialEffectId: 'ie');
      final start =
          roundTrip(
                const StartMessage(
                  matchId: 'm-1',
                  seed: 4294967295,
                  hostDeck: deck,
                  clientDeck: DeckOffer(cardIds: ['c'], initialEffectId: 'x'),
                ),
              )
              as StartMessage;
      expect(start.matchId, 'm-1');
      expect(start.seed, 4294967295);
      expect(start.hostDeck.cardIds, ['a', 'b', 'b']);
      expect(start.clientDeck.initialEffectId, 'x');

      final applied =
          roundTrip(
                const AppliedMessage(
                  seq: 12,
                  action: ReadyAction(Player.one),
                  fingerprint: 99,
                ),
              )
              as AppliedMessage;
      expect(applied.seq, 12);
      expect(applied.action, const ReadyAction(Player.one));
      expect(applied.fingerprint, 99);

      final pick =
          roundTrip(const TradePickMessage(keepCardId: 5)) as TradePickMessage;
      expect(pick.keepCardId, 5);
      expect(pick.giveCardId, isNull);
    });

    test('an unknown message is a FormatException', () {
      expect(
        () => VersusMessage.decode('{"type":"dance","v":1}'),
        throwsFormatException,
      );
    });
  });

  group('peer names (RF-18)', () {
    test('a reconnecting tablet carries the match tag', () {
      final tag = PeerName.tagOf('0a1b2c3d-0000-4000-8000-000000000000');
      final name = PeerName.parse(PeerName('ana', tag).toString());
      expect(name.username, 'ana');
      expect(name.matchTag, '0a1b2c3d');
    });

    test('a "#" in a username is not a tag', () {
      final name = PeerName.parse('ana#1');
      expect(name.username, 'ana#1');
      expect(name.matchTag, isNull);
    });
  });

  group('determinism', () {
    test('the same decks and seed give the same match on both tablets', () {
      final random = Random(7);
      final one = randomDeck(catalog.activeCards, random);
      final two = randomDeck(catalog.activeCards, random);
      GameMatch build() =>
          GameMatch(playerOne: one, playerTwo: two, random: Random(42));
      final host = build();
      final client = build();
      expect(matchFingerprint(host), matchFingerprint(client));

      host.revealCreatures();
      client.revealCreatures();
      expect(matchFingerprint(host), matchFingerprint(client));
      expect(
        findMatchCard(client, host.area(Player.one).creatureInPlay!.creature.id)
            ?.card
            .id,
        host.area(Player.one).creatureInPlay!.creature.card.id,
      );
    });

    test('a card choice is resolved with the cards of the match', () {
      final random = Random(3);
      final match = GameMatch(
        playerOne: randomDeck(catalog.activeCards, random),
        playerTwo: randomDeck(catalog.activeCards, random),
        random: Random(1),
      );
      final top = match.area(Player.two).deck.first;
      final choice = CardChoiceData(top.id).resolve(match);
      expect(choice, isA<CardChoice>());
      expect((choice! as CardChoice).card, top);
      expect(const CardChoiceData(99999).resolve(match), isNull);
    });
  });

  group('trade options (RF-13)', () {
    GameMatch finished(int seed) {
      final random = Random(seed);
      final match = GameMatch(
        playerOne: randomDeck(catalog.activeCards, random),
        playerTwo: randomDeck(catalog.activeCards, random),
        random: Random(seed),
      );
      while (match.phase != MatchPhase.finished) {
        switch (match.phase) {
          case MatchPhase.reveal:
            match.revealCreatures();
          case MatchPhase.play:
            match.resolveClash();
          case MatchPhase.afterClash:
            match.declineCommitment();
          case MatchPhase.finished:
            break;
        }
      }
      return match;
    }

    test('the winner keeps a rival card and gives back one of their own', () {
      for (var seed = 0; seed < 20; seed++) {
        final match = finished(seed);
        final options = TradeOptions.of(match);
        final winner = match.result.winner;
        if (winner == null) {
          expect(options.hasTrade, isFalse);
          expect(options.isValidPick(0, null), isFalse);
          continue;
        }
        expect(options.hasTrade, isTrue);
        expect(
          options.keepOptions.every((card) => card.owner == winner.opponent),
          isTrue,
        );
        expect(
          options.giveOptions.every((card) => card.owner == winner),
          isTrue,
        );
        final keep = options.keepOptions.first;
        if (options.onlyReceives) {
          expect(options.isValidPick(keep.id, null), isTrue);
        } else {
          final give = options.giveOptions.first;
          expect(options.isValidPick(keep.id, give.id), isTrue);
          // Si tiene cartas propias en el Trophy Stack rival, debe entregar.
          expect(options.isValidPick(keep.id, null), isFalse);
          // No puede entregar una carta que no está en el Trophy Stack rival.
          expect(options.isValidPick(keep.id, keep.id), isFalse);
        }
      }
    });

    test('a tie in trophies means no trade', () {
      var sawDraw = false;
      for (var seed = 0; seed < 200 && !sawDraw; seed++) {
        final match = finished(seed);
        if (match.result.winner != null) continue;
        sawDraw = true;
        expect(TradeOptions.of(match).hasTrade, isFalse);
        expect(TradeOptions.of(match).winner, isNull);
      }
    });
  });
}
