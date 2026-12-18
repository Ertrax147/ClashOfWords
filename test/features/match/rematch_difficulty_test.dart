import 'dart:math';

import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/match/presentation/match_controller.dart';
import 'package:clash_of_words/features/match/presentation/match_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_engine/game_engine.dart';

import 'match_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardCatalog catalog;

  setUpAll(() async {
    catalog = await AssetCatalogRepository().loadCatalog();
  });

  testWidgets('Play again keeps the difficulty the match was started with', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [matchRandomProvider.overrideWithValue(Random(1))],
    );
    addTearDown(container.dispose);
    // Mazos de una sola carta: la partida termina al agotarse los Decks.
    final controller = container.read(matchControllerProvider.notifier)
      ..startMatch(
        catalog,
        humanDeck: PlayerDeck(
          cards: [creatureOf(catalog, Rarity.common)],
          initialEffect: effectOf(catalog, InitialEffectKind.respect),
        ),
        systemDeck: PlayerDeck(
          cards: [creatureOf(catalog, Rarity.uncommon)],
          initialEffect: effectOf(catalog, InitialEffectKind.respect),
        ),
        difficulty: OpponentDifficulty.normal,
        shuffle: false,
      );

    var steps = 0;
    while (viewOf(container).match.phase != MatchPhase.finished) {
      expect(steps++, lessThan(20));
      if (viewOf(container).match.phase == MatchPhase.reveal) {
        controller.reveal();
      } else if (viewOf(container).match.phase == MatchPhase.play) {
        controller.clash();
        if (viewOf(container).awaitingCommitment) {
          controller.declineCommitment();
        }
      } else {
        controller.declineCommitment();
      }
      skipEvents(container);
    }
    expect(viewOf(container).difficulty, OpponentDifficulty.normal);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: MatchScreen()),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Play again'));
    await tester.pump();

    final after = container.read(matchControllerProvider)!;
    expect(after.match.phase, MatchPhase.reveal);
    expect(after.difficulty, OpponentDifficulty.normal);
  });
}
