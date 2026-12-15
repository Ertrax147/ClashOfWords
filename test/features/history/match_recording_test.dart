import 'dart:math';

import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/history/domain/match_record.dart';
import 'package:clash_of_words/features/history/history_providers.dart';
import 'package:clash_of_words/features/match/presentation/match_controller.dart';
import 'package:clash_of_words/features/match/presentation/match_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_engine/game_engine.dart';

import '../match/match_fixtures.dart';
import 'fake_match_history_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardCatalog catalog;

  setUpAll(() async {
    catalog = await AssetCatalogRepository().loadCatalog();
  });

  ProviderContainer containerWith(FakeMatchHistoryRepository history) {
    final container = ProviderContainer(
      overrides: [
        matchRandomProvider.overrideWithValue(Random(1)),
        matchHistoryRepositoryProvider.overrideWithValue(history),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  /// Mazo de una sola Creature de [rarity]: la partida termina tras un
  /// Clash, al agotarse los Decks.
  PlayerDeck oneCardDeck(Rarity rarity) => PlayerDeck(
    cards: [creatureOf(catalog, rarity)],
    initialEffect: effectOf(catalog, InitialEffectKind.respect),
  );

  /// Juega la partida de [container] hasta el final: el estudiante juega
  /// todo lo que puede y nunca usa Commitment.
  void playToTheEnd(ProviderContainer container) {
    final controller = controllerOf(container);
    var steps = 0;
    while (viewOf(container).match.phase != MatchPhase.finished) {
      expect(steps++, lessThan(400));
      final match = viewOf(container).match;
      if (match.phase == MatchPhase.reveal) {
        controller.reveal();
      } else if (match.phase == MatchPhase.play) {
        for (final card in match.area(humanPlayer).hand) {
          if (match.phase == MatchPhase.play) controller.playCard(card);
        }
        if (match.phase == MatchPhase.play) controller.clash();
        if (viewOf(container).awaitingCommitment) {
          controller.declineCommitment();
        }
      } else {
        controller.declineCommitment();
      }
      skipEvents(container);
    }
  }

  test('finishing a match saves exactly one record with its result', () {
    final history = FakeMatchHistoryRepository();
    final container = containerWith(history);
    controllerOf(container).startMatch(
      catalog,
      humanDeck: oneCardDeck(Rarity.rare),
      systemDeck: oneCardDeck(Rarity.common),
      difficulty: OpponentDifficulty.normal,
      shuffle: false,
    );

    expect(history.records, isEmpty);
    playToTheEnd(container);

    expect(history.records, hasLength(1));
    final record = history.records.single;
    final result = viewOf(container).match.result;
    expect(record.mode, MatchMode.vsSystem);
    expect(record.difficulty, MatchDifficulty.normal);
    expect(record.outcome, MatchOutcome.win);
    expect(record.myTrophies, result.trophiesOfOne);
    expect(record.opponentTrophies, result.trophiesOfTwo);
    expect(record.myTrophies, greaterThan(record.opponentTrophies));
    expect(record.synced, isFalse);
  });

  test('a lost match is saved as a defeat', () {
    final history = FakeMatchHistoryRepository();
    final container = containerWith(history);
    controllerOf(container).startMatch(
      catalog,
      humanDeck: oneCardDeck(Rarity.common),
      systemDeck: oneCardDeck(Rarity.rare),
      shuffle: false,
    );

    playToTheEnd(container);

    final record = history.records.single;
    expect(record.outcome, MatchOutcome.loss);
    expect(record.difficulty, MatchDifficulty.easy);
    expect(record.myTrophies, lessThan(record.opponentTrophies));
  });

  test('full random matches are each saved once with the right outcome', () {
    for (var seed = 0; seed < 5; seed++) {
      final history = FakeMatchHistoryRepository();
      final container = ProviderContainer(
        overrides: [
          matchRandomProvider.overrideWithValue(Random(seed)),
          matchHistoryRepositoryProvider.overrideWithValue(history),
        ],
      );
      addTearDown(container.dispose);
      controllerOf(container).startMatch(catalog);

      playToTheEnd(container);

      final record = history.records.single;
      final result = viewOf(container).match.result;
      expect(record.myTrophies, result.trophiesOfOne);
      expect(record.opponentTrophies, result.trophiesOfTwo);
      expect(record.outcome, switch (result.winner) {
        null => MatchOutcome.draw,
        Player.one => MatchOutcome.win,
        Player.two => MatchOutcome.loss,
      });
    }
  });

  test('a demo match is not saved', () {
    final history = FakeMatchHistoryRepository();
    final container = containerWith(history);
    controllerOf(container).startMatch(
      catalog,
      humanDeck: oneCardDeck(Rarity.rare),
      systemDeck: oneCardDeck(Rarity.common),
      shuffle: false,
      recordHistory: false,
    );

    playToTheEnd(container);

    expect(history.records, isEmpty);
  });

  testWidgets('Play again starts a new match that gets its own record', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final history = FakeMatchHistoryRepository();
    final container = containerWith(history);
    controllerOf(container).startMatch(
      catalog,
      humanDeck: oneCardDeck(Rarity.rare),
      systemDeck: oneCardDeck(Rarity.common),
      shuffle: false,
    );
    playToTheEnd(container);
    expect(history.records, hasLength(1));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: MatchScreen()),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Play again'));
    await tester.pump();

    expect(history.records, hasLength(1));
    playToTheEnd(container);

    expect(history.records, hasLength(2));
    expect(history.records[0].id, isNot(history.records[1].id));
  });
}
