import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/match/presentation/match_screen.dart';
import 'package:clash_of_words/features/match/presentation/widgets/card_piles.dart';
import 'package:clash_of_words/features/match/presentation/widgets/card_view.dart';
import 'package:clash_of_words/features/match/presentation/widgets/clash_result_banner.dart';
import 'package:clash_of_words/features/match/presentation/widgets/player_colors.dart';
import 'package:clash_of_words/features/match/presentation/widgets/move_layer.dart';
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

  /// Partida en la que el estudiante gana el primer Clash por Rarity.
  ProviderContainer winningMatch() => startGame(
    catalog,
    human: [creatureOf(catalog, Rarity.uncommon)],
    system: [creatureOf(catalog, Rarity.common)],
    humanKind: InitialEffectKind.leadership,
  );

  Future<void> showMatch(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: MatchScreen()),
      ),
    );
  }

  group('the empty places of the table', () {
    testWidgets('show an icon and the color of their owner', (tester) async {
      await showMatch(tester, winningMatch());

      final slots = tester
          .widgetList<EmptyCardSlot>(find.byType(EmptyCardSlot))
          .where((slot) => slot.label == 'Creature')
          .toList();
      expect(slots, hasLength(2));
      expect(slots.map((slot) => slot.icon), everyElement(isNotNull));
      expect(slots.map((slot) => slot.color.toARGB32() | 0xFF000000), {
        systemColor.toARGB32(),
        humanColor.toARGB32(),
      });
    });
  });

  group('each player has a color', () {
    testWidgets('on the borders of the Trophy Stacks', (tester) async {
      await showMatch(tester, winningMatch());

      final fans = tester.widgetList<TrophyFan>(find.byType(TrophyFan));
      expect(fans.map((fan) => fan.color), [systemColor, humanColor]);
    });
  });

  group('the Clash result', () {
    testWidgets('appears once, with a short animation, in the winner color', (
      tester,
    ) async {
      final container = winningMatch();
      controllerOf(container).reveal();
      skipEvents(container);
      await showMatch(tester, container);

      controllerOf(container).clash();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final banner = find.byType(ClashResultBanner);
      expect(banner, findsOne);
      FadeTransition fade() => tester.widget<FadeTransition>(
        find.descendant(of: banner, matching: find.byType(FadeTransition)),
      );
      expect(fade().opacity.value, lessThan(1));
      expect(
        resultColor(tester.widget<ClashResultBanner>(banner).result),
        humanColor,
      );

      // No se adelanta al golpe: aparece cuando ya pasó.
      await tester.pump(MoveLayer.clashImpactAt);
      expect(fade().opacity.value, lessThan(1));

      await tester.pumpAndSettle();
      expect(fade().opacity.value, 1);
      expect(find.text('You win the Clash by Rarity.'), findsOne);
    });

    testWidgets('appears at once when the system turns animations off', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ClashResultBanner(result: ClashTie(TieReason.sameClass)),
          ),
        ),
      );

      final fade = tester.widget<FadeTransition>(_bannerFade);
      expect(fade.opacity.value, 1);
    });

    testWidgets('animates again for a new Clash with the same result', (
      tester,
    ) async {
      Future<void> show(int clash) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ClashResultBanner(
              key: ValueKey(clash),
              result: const ClashTie(TieReason.samePower),
            ),
          ),
        ),
      );
      double opacity() =>
          tester.widget<FadeTransition>(_bannerFade).opacity.value;

      await show(1);
      await tester.pumpAndSettle();
      expect(opacity(), 1);

      await show(2);
      expect(opacity(), lessThan(1));
    });
  });
}

/// La transición de opacidad del resultado del Clash.
final _bannerFade = find.descendant(
  of: find.byType(ClashResultBanner),
  matching: find.byType(FadeTransition),
);
