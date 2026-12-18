import 'dart:math';

import 'package:clash_of_words/core/theme/app_theme.dart';
import 'package:clash_of_words/features/catalog/catalog_providers.dart';
import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/collection/collection_providers.dart';
import 'package:clash_of_words/features/collection/domain/collection.dart';
import 'package:clash_of_words/features/deck_builder/deck_providers.dart';
import 'package:clash_of_words/features/deck_builder/domain/saved_deck.dart';
import 'package:clash_of_words/features/deck_builder/presentation/deck_builder_controller.dart';
import 'package:clash_of_words/features/deck_builder/presentation/deck_builder_screen.dart';
import 'package:clash_of_words/features/deck_builder/presentation/deck_panel_widgets.dart';
import 'package:clash_of_words/features/match/presentation/widgets/card_view.dart';
import 'package:clash_of_words/features/profile/domain/player_profile.dart';
import 'package:clash_of_words/features/profile/profile_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardCatalog catalog;
  late SavedDeck validDeck;
  late Collection collection;

  setUpAll(() async {
    catalog = await AssetCatalogRepository().loadCatalog();
    validDeck = starterSavedDeck(catalog, Random(3), 'starter');
    // Una copia de cada carta del mazo inicial, como en la primera entrega.
    collection = const Collection().withAdded([
      for (final entry in validDeck.copies.entries) entry.key,
      validDeck.initialEffectId!,
    ], CardOrigin.starterDeck);
  });

  Future<ProviderContainer> pumpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        catalogProvider.overrideWith((ref) => catalog),
        collectionProvider.overrideWith((ref) => collection),
        savedDecksProvider.overrideWith((ref) => const <SavedDeck>[]),
        activeDeckIdProvider.overrideWith((ref) => null),
        profileProvider.overrideWith(
          (ref) => Stream.value(PlayerProfile(username: 'ana', coins: 100)),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const DeckBuilderScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    return container;
  }

  // El encabezado del panel del mazo se desplaza junto con la lista de
  // cartas: lo de abajo se ve después de desplazar el panel.
  Future<void> scrollDeckPanelTo(WidgetTester tester, Finder target) =>
      tester.scrollUntilVisible(
        target,
        200,
        scrollable: find
            .descendant(
              of: find.ancestor(
                of: find.byType(DeckProgress),
                matching: find.byType(ListView),
              ),
              matching: find.byType(Scrollable),
            )
            .first,
      );
  FilledButton saveButton(WidgetTester tester) => tester.widget<FilledButton>(
    find.ancestor(
      of: find.text('Save deck'),
      matching: find.byType(FilledButton),
    ),
  );

  testWidgets('an empty deck says what it still needs and cannot be saved', (
    tester,
  ) async {
    await pumpScreen(tester);

    expect(find.text('0 / 25 cards'), findsOneWidget);
    expect(find.text('20 more cards needed'), findsOneWidget);
    expect(find.text('Choose an Initial Effect'), findsOneWidget);
    await scrollDeckPanelTo(tester, find.text('Tap a card to add it.'));
    expect(find.text('Tap a card to add it.'), findsOneWidget);
    expect(saveButton(tester).onPressed, isNull);
  });

  testWidgets('tapping a card adds it to the grouped list with its copies', (
    tester,
  ) async {
    final container = await pumpScreen(tester);

    await tester.tap(find.byType(CardView).first);
    await tester.pump(const Duration(milliseconds: 100));
    // El aviso del mazo y el vuelo de la carta terminan sin bloquear nada.
    await tester.pump(const Duration(milliseconds: 500));

    expect(container.read(deckBuilderProvider).cardCount, 1);
    expect(find.text('1 / 25 cards'), findsOneWidget);
    await scrollDeckPanelTo(tester, find.byType(DeckRow));
    expect(find.byType(DeckRow), findsOneWidget);
    expect(find.text('x1'), findsOneWidget);
    expect(find.text('19 more cards needed'), findsOneWidget);
    // La colección tiene una sola copia: la carta muestra 1/1.
    expect(find.text('1/1'), findsOneWidget);
  });

  testWidgets('a valid deck turns the hints green and enables Save', (
    tester,
  ) async {
    final container = await pumpScreen(tester);

    container.read(deckBuilderProvider.notifier).load(validDeck);
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Ready to save'), findsOneWidget);
    expect(find.textContaining('more cards needed'), findsNothing);
    expect(find.text('Choose an Initial Effect'), findsNothing);
    expect(saveButton(tester).onPressed, isNotNull);
  });

  testWidgets('the Initial Effect slot opens the Initial Effects filter', (
    tester,
  ) async {
    await pumpScreen(tester);

    await tester.tap(find.byKey(const ValueKey('initial-effect-empty')));
    await tester.pump(const Duration(milliseconds: 100));

    // Con el filtro puesto solo quedan Initial Effects en la grilla.
    expect(find.text('Initial Effects'), findsWidgets);
  });

  testWidgets('the search box filters the grid by name', (tester) async {
    await pumpScreen(tester);
    final before = tester.widgetList(find.byType(CardView)).length;

    await tester.enterText(find.byType(TextField).first, 'zzzz');
    await tester.pump(const Duration(milliseconds: 100));

    expect(before, greaterThan(0));
    expect(find.text('No cards match these filters.'), findsOneWidget);
  });
}
