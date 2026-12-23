import 'package:clash_of_words/core/effects/card_3d.dart';
import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/match/presentation/widgets/clash_effects.dart';
import 'package:clash_of_words/features/match/presentation/widgets/match_finale.dart';
import 'package:clash_of_words/features/versus/presentation/trade_animation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_engine/game_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardCatalog catalog;

  setUpAll(() async {
    catalog = await AssetCatalogRepository().loadCatalog();
  });

  group('the impact of a Clash', () {
    test('is different for every Class of the catalog', () {
      final classes = {
        for (final card in catalog.cardsOf<Creature>()) card.cardClass,
      };
      final effects = classes.map(ClashEffect.of).toList();
      expect(effects.map((e) => e.color).toSet(), hasLength(classes.length));
    });

    test('exists and is stable for a Class added by the teacher', () {
      final effect = ClashEffect.of(CardClass('Volcanic'));
      expect(effect.bursts, isNotEmpty);
      expect(effect.color, ClashEffect.of(CardClass('Volcanic')).color);
    });

    testWidgets('can be painted at every moment for every Class', (
      tester,
    ) async {
      final classes = {
        for (final card in catalog.cardsOf<Creature>()) card.cardClass,
        CardClass('Volcanic'),
      };
      for (final cardClass in classes) {
        final effect = ClashEffect.of(cardClass);
        for (final progress in [0.0, 0.05, 0.4, 0.95]) {
          await tester.pumpWidget(
            CustomPaint(
              size: const Size(400, 400),
              painter: ClashImpactPainter(
                effect: effect,
                flecks: const [],
                center: const Offset(200, 200),
                unit: 150,
                progress: progress,
                seconds: progress * 0.85,
                downward: false,
              ),
            ),
          );
          expect(tester.takeException(), isNull);
        }
      }
    });
  });

  group('the end of the match', () {
    for (final outcome in MatchOutcome.values) {
      testWidgets('is celebrated and then goes away (${outcome.name})', (
        tester,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            home: MatchFinale(
              outcome: outcome,
              cards: catalog.cardsOf<Creature>().take(9).toList(),
              catalog: catalog,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.byType(Card3D), findsNWidgets(MatchFinale.maxCards));
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 400));
        }
        await tester.pumpAndSettle();
        expect(find.byType(CustomPaint).evaluate().length, lessThan(5));
        expect(find.byType(Card3D), findsNothing);
      });
    }

    testWidgets('is skipped when the system turns animations off', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: MatchFinale(
            outcome: MatchOutcome.win,
            cards: catalog.cardsOf<Creature>().take(3).toList(),
            catalog: catalog,
          ),
        ),
      );
      expect(find.byType(Card3D), findsNothing);
    });
  });

  group('the card trade', () {
    Future<void> show(
      WidgetTester tester, {
      GameCard? received,
      GameCard? given,
    }) => tester.pumpWidget(
      MaterialApp(
        home: TradeReveal(
          received: received,
          given: given,
          catalog: catalog,
          child: const Text('Result'),
        ),
      ),
    );

    testWidgets('shows both cards and then the result', (tester) async {
      final cards = catalog.cardsOf<Creature>().take(2).toList();
      await show(tester, received: cards[0], given: cards[1]);
      await tester.pump(const Duration(milliseconds: 1400));
      expect(find.byType(Card3D), findsNWidgets(2));
      expect(find.text('Result'), findsNothing);

      await tester.pumpAndSettle();
      expect(find.text('Result'), findsOne);
    });

    testWidgets('is skipped with a tap', (tester) async {
      final card = catalog.cardsOf<Creature>().first;
      await show(tester, given: card);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byType(TradeReveal));
      await tester.pump();
      expect(find.text('Result'), findsOne);
    });
  });
}
