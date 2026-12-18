import 'dart:math';

import 'package:clash_of_words/core/theme/app_theme.dart';
import 'package:clash_of_words/features/catalog/catalog_providers.dart';
import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/deck_builder/domain/saved_deck.dart';
import 'package:clash_of_words/features/home/presentation/starter_loot_dialog.dart';
import 'package:clash_of_words/features/shop/presentation/reveal_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardCatalog catalog;
  late SavedDeck deck;

  setUpAll(() async {
    catalog = await AssetCatalogRepository().loadCatalog();
    deck = starterSavedDeck(catalog, Random(5), 'starter');
  });

  Future<void> pumpDialog(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [catalogProvider.overrideWith((ref) => catalog)],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(body: StarterLootDialog(deck: deck)),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  /// Abre el cofre y espera a que termine de temblar.
  Future<void> openChest(WidgetTester tester) async {
    await tester.tap(find.text('Open Chest'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('the chest shakes and then deals the cards face down', (
    tester,
  ) async {
    await pumpDialog(tester);
    expect(find.text('22 Cards'), findsOneWidget);

    await tester.tap(find.text('Open Chest'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // A mitad del temblor el botón ya no se puede volver a tocar.
    expect(find.text('Starter Loot'), findsOneWidget);
    expect(find.byType(FlipRevealCard), findsNothing);

    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(FlipRevealCard), findsNWidgets(22));
    expect(find.textContaining('Opening your cards'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);
    expect(find.byType(RaritySummary), findsNothing);
  });

  testWidgets('Skip reveals everything and shows the Rarity summary', (
    tester,
  ) async {
    await pumpDialog(tester);
    await openChest(tester);

    await tester.tap(find.text('Skip'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('You got 22 cards!'), findsOneWidget);
    expect(find.byType(RaritySummary), findsOneWidget);
    expect(find.text('1 Initial Effect'), findsOneWidget);
    expect(find.text('Understood'), findsOneWidget);
    expect(find.text('Skip'), findsNothing);
  });

  testWidgets('the cards come out from the most common to the rarest', (
    tester,
  ) async {
    await pumpDialog(tester);
    await openChest(tester);

    final cards = tester
        .widgetList<FlipRevealCard>(find.byType(FlipRevealCard))
        .map((flip) => flip.card)
        .toList();
    int order(card) => rarityOfCard(card)?.index ?? 99;
    final orders = cards.map(order).toList();
    expect([...orders]..sort(), orders);
    // El Initial Effect sale al final.
    expect(orders.last, 99);
  });
}
