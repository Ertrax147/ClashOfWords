import 'package:clash_of_words/core/theme/app_colors.dart';
import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/match/presentation/match_controller.dart';
import 'package:clash_of_words/features/match/presentation/widgets/event_overlay.dart';
import 'package:clash_of_words/features/match/presentation/widgets/zone_keys.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_engine/game_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardCatalog catalog;

  setUpAll(() async {
    catalog = await AssetCatalogRepository().loadCatalog();
  });

  testWidgets('the caption sits in its own panel and fits a phone-sized '
      'screen', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const caption = "Opponent revealed Scissors Hands → to the opponent's hand";
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ZoneKeyScope(
            child: EventOverlay(
              event: MatchEvent(
                card: catalog.cardsOf<Item>().first,
                cardId: 1,
                caption: caption,
              ),
              catalog: catalog,
              onDone: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.takeException(), isNull);
    final panel = find.ancestor(
      of: find.text(caption),
      matching: find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration! as BoxDecoration).color == AppColors.panel,
      ),
    );
    expect(panel, findsOneWidget);
    final screen = Offset.zero & const Size(800, 360);
    expect(screen.contains(tester.getRect(panel).bottomRight), isTrue);
    expect(find.text('Tap to continue'), findsOneWidget);

    // Se cierra tocándolo, para no dejar temporizadores pendientes.
    await tester.tap(find.byType(EventOverlay));
    await tester.pumpAndSettle();
  });
}
