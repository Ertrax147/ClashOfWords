import 'dart:math';

import 'package:clash_of_words/app.dart';
import 'package:clash_of_words/core/widgets/chunky_button.dart';
import 'package:clash_of_words/features/auth/auth_providers.dart';
import 'package:clash_of_words/features/auth/domain/app_user.dart';
import 'package:clash_of_words/features/catalog/catalog_providers.dart';
import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/collection/collection_providers.dart';
import 'package:clash_of_words/features/collection/domain/collection.dart';
import 'package:clash_of_words/features/deck_builder/deck_providers.dart';
import 'package:clash_of_words/features/deck_builder/domain/saved_deck.dart';
import 'package:clash_of_words/features/history/history_providers.dart';
import 'package:clash_of_words/features/match/presentation/match_controller.dart';
import 'package:clash_of_words/features/profile/domain/player_profile.dart';
import 'package:clash_of_words/features/profile/profile_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_engine/game_engine.dart';

import '../history/fake_match_history_repository.dart';

/// Sesión fija de estudiante, para no depender de `SharedPreferences`.
class _FixedSession extends SessionController {
  _FixedSession(this._user);

  final AppUser? _user;

  @override
  Future<AppUser?> build() async => _user;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardCatalog catalog;

  setUpAll(() async {
    catalog = await AssetCatalogRepository().loadCatalog();
  });

  /// Un contenedor con el catálogo, los mazos y el perfil ya resueltos, para
  /// que la pantalla no dependa de los assets ni de SharedPreferences.
  ProviderContainer containerWith({
    int seed = 7,
    int coins = 100,
    List<SavedDeck> decks = const [],
    String? activeId,
    CardCatalog? catalogOverride,
  }) {
    final container = ProviderContainer(
      overrides: [
        catalogProvider.overrideWith((ref) => catalogOverride ?? catalog),
        savedDecksProvider.overrideWith((ref) => decks),
        activeDeckIdProvider.overrideWith((ref) => activeId),
        matchRandomProvider.overrideWithValue(Random(seed)),
        sessionProvider.overrideWith(
          () => _FixedSession(
            const Student(id: 'test-student', username: 'ana', courseId: ''),
          ),
        ),
        profileProvider.overrideWith(
          (ref) => Stream.value(PlayerProfile(username: 'ana', coins: coins)),
        ),
        collectionProvider.overrideWith((ref) => const Collection()),
        // El mazo inicial ya se entregó en este contenedor de pruebas.
        starterDeckGrantProvider.overrideWith((ref) async => null),
        matchHistoryRepositoryProvider.overrideWithValue(
          FakeMatchHistoryRepository(),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  /// Pumps hasta que aparece [finder], sin `pumpAndSettle`, que se cuelga
  /// mientras el indicador de progreso gira.
  Future<void> pumpUntil(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 50 && finder.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<ProviderContainer> pumpMenu(
    WidgetTester tester, {
    ProviderContainer? with_,
  }) async {
    final container = with_ ?? containerWith(coins: 250);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const ClashOfWordsApp(),
      ),
    );
    await pumpUntil(tester, find.text('Play a Clash'));
    return container;
  }

  testWidgets('warns when a card of the active deck was disabled', (
    tester,
  ) async {
    final creatures = catalog.cardsOf<Creature>().take(20).toList();
    final deck = SavedDeck(
      id: 'd1',
      name: 'Mine',
      copies: {for (final c in creatures) c.id: 1},
      initialEffectId: catalog.cardsOf<InitialEffect>().first.id,
    );
    final disabled = CardCatalog([
      for (final entry in catalog.entries)
        entry.card.id == creatures.first.id
            ? entry.copyWith(active: false)
            : entry,
    ]);

    // Con todas sus cartas activas no hay aviso.
    await pumpMenu(
      tester,
      with_: containerWith(decks: [deck], activeId: deck.id),
    );
    expect(find.text('A card in your deck was disabled'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await pumpMenu(
      tester,
      with_: containerWith(
        decks: [deck],
        activeId: deck.id,
        catalogOverride: disabled,
      ),
    );
    await pumpUntil(tester, find.text('A card in your deck was disabled'));

    expect(find.text('A card in your deck was disabled'), findsOneWidget);
  });

  testWidgets('shows the nickname and the coins in the top bar', (
    tester,
  ) async {
    await pumpMenu(tester);
    await pumpUntil(tester, find.text('250'));

    expect(find.text('ana'), findsOneWidget);
    expect(find.text('250'), findsOneWidget);
  });

  testWidgets('Play opens the mode selection screen (RF-15, RF-16)', (
    tester,
  ) async {
    await pumpMenu(tester);

    await tester.tap(find.text('Play a Clash'));
    await pumpUntil(tester, find.text('Play vs System (Normal)'));

    expect(find.text('Play vs System (Easy)'), findsOneWidget);
    expect(find.text('Play vs System (Normal)'), findsOneWidget);
    final oneVsOne = tester.widget<OutlinedButton>(
      find.ancestor(
        of: find.text('1 vs 1 (Coming soon)'),
        matching: find.byType(OutlinedButton),
      ),
    );
    expect(oneVsOne.onPressed, isNull);
  });

  testWidgets('Play vs System (Normal) starts a match against the system', (
    tester,
  ) async {
    final container = await pumpMenu(tester);

    await tester.tap(find.text('Play a Clash'));
    await pumpUntil(tester, find.text('Play vs System (Normal)'));
    await tester.tap(find.text('Play vs System (Normal)'));
    await tester.pump();

    final view = container.read(matchControllerProvider);
    expect(view, isNotNull);
    expect(view!.match.phase, MatchPhase.reveal);
  });

  testWidgets('Decks opens the Deck Builder', (tester) async {
    await pumpMenu(tester);

    await tester.tap(find.text('Deck Builder'));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Deck Builder'), findsOneWidget);
  });

  testWidgets('Card catalog opens the catalog screen', (tester) async {
    await pumpMenu(tester);

    await tester.tap(find.text('Card catalog'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Card catalog'), findsOneWidget);
  });

  testWidgets('Demo mode opens the demo setup screen', (tester) async {
    await pumpMenu(tester);

    await tester.tap(find.text('Demo mode'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Demo mode'), findsOneWidget);
  });

  testWidgets('Collection opens the collection screen', (tester) async {
    await pumpMenu(tester);

    await tester.tap(find.text('Collection'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Collection'), findsOneWidget);
  });

  testWidgets('History opens the match history (CU-13)', (tester) async {
    await pumpMenu(tester);

    await tester.tap(find.text('History'));
    await pumpUntil(tester, find.text('Cards obtained'));

    expect(find.text('Matches'), findsOneWidget);
    expect(find.text('Cards obtained'), findsOneWidget);
    expect(find.text('Coming soon'), findsNothing);
  });

  testWidgets('Shop opens the shop window (CU-11)', (tester) async {
    await pumpMenu(tester);

    await tester.tap(find.byTooltip('Shop'));
    await pumpUntil(tester, find.text('Vocabulary Card Shop'));

    expect(find.text('Buy Pack for 50 Coins'), findsOneWidget);
    expect(find.text('Coming soon'), findsNothing);
  });

  testWidgets('the bag icon opens the shop and the gift icon the code '
      'redemption (CU-11, CU-12)', (tester) async {
    await pumpMenu(tester);

    await tester.tap(find.byIcon(Icons.shopping_bag_outlined));
    await pumpUntil(tester, find.text('Vocabulary Card Shop'));
    expect(find.text('Vocabulary Card Shop'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.card_giftcard));
    await pumpUntil(tester, find.text('Redeem Reward Code'));
    expect(find.text('Redeem Reward Code'), findsOneWidget);
  });

  testWidgets('Game Rules opens the four numbered rules', (tester) async {
    await pumpMenu(tester);

    await tester.tap(find.text('Game Rules'));
    await pumpUntil(tester, find.text('Build your deck'));

    expect(find.text('Build your deck'), findsOneWidget);
    expect(find.text('Reveal and play'), findsOneWidget);
    expect(find.text('Clash rules'), findsOneWidget);
    expect(find.text('Learn the words'), findsOneWidget);
    for (final number in ['1', '2', '3', '4']) {
      expect(find.text(number), findsOneWidget);
    }
  });

  testWidgets('every menu button is at least 48 dp tall and wide (RNF-10)', (
    tester,
  ) async {
    await pumpMenu(tester);

    final buttons = <Finder>[
      for (final label in [
        'Deck Builder',
        'Play a Clash',
        'Collection',
        'History',
        'Card catalog',
        'Demo mode',
      ])
        find.byKey(ValueKey('menu-$label')),
      find.byTooltip('Shop'),
      find.byTooltip('Redeem code'),
      find.widgetWithText(ChunkyButton, 'Game Rules'),
      find.widgetWithText(TextButton, 'Sign out'),
    ];
    for (final button in buttons) {
      expect(button, findsOneWidget);
      final size = tester.getSize(button);
      expect(size.height, greaterThanOrEqualTo(48), reason: '$button');
      expect(size.width, greaterThanOrEqualTo(48), reason: '$button');
    }
  });

  testWidgets('menu text is at least 14 pt (RNF-10)', (tester) async {
    await pumpMenu(tester);

    for (final text in tester.widgetList<Text>(find.byType(Text))) {
      final size =
          text.style?.fontSize ??
          DefaultTextStyle.of(
            tester.element(find.byWidget(text)),
          ).style.fontSize;
      if (size != null) expect(size, greaterThanOrEqualTo(14));
    }
  });
}
