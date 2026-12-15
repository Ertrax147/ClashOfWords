import 'dart:math';

import 'package:clash_of_words/core/connectivity/connectivity_service.dart';
import 'package:clash_of_words/features/auth/auth_providers.dart';
import 'package:clash_of_words/features/auth/domain/app_user.dart';
import 'package:clash_of_words/features/catalog/catalog_providers.dart';
import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/shop/domain/redeem_code.dart';
import 'package:clash_of_words/features/shop/presentation/pack_opening_screen.dart';
import 'package:clash_of_words/features/shop/presentation/shop_screen.dart';
import 'package:clash_of_words/features/shop/shop_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_engine/game_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FixedSession extends SessionController {
  @override
  Future<AppUser?> build() async =>
      const Student(id: 'id', username: 'ana', courseId: '');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardCatalog catalog;

  setUpAll(() async {
    catalog = await AssetCatalogRepository().loadCatalog();
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pumpUntil(WidgetTester tester, Finder finder) async {
    // SharedPreferences y los repositorios terminan en tiempo real, así que
    // se les da un respiro entre cada frame.
    for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  group('PackOpeningScreen', () {
    Future<List<String>> pumpOpening(WidgetTester tester) async {
      final ids = [
        catalog.cardsOf<Creature>().first.id,
        catalog.cardsOf<Item>().first.id,
        catalog.cardsOf<Effect>().first.id,
      ];
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [catalogProvider.overrideWith((ref) => catalog)],
          child: MaterialApp(home: PackOpeningScreen(cardIds: ids)),
        ),
      );
      await pumpUntil(tester, find.byKey(const ValueKey('pack-card-0')));
      return ids;
    }

    testWidgets('starts face down and flips on tap (CU-11)', (tester) async {
      await pumpOpening(tester);

      expect(find.byIcon(Icons.help_outline), findsNWidgets(3));
      expect(find.byType(Image), findsNothing);

      await tester.tap(find.byKey(const ValueKey('pack-card-0')));
      // El primer frame arranca la animación; el segundo la termina.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.byIcon(Icons.help_outline), findsNWidgets(2));
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('Add to collection unlocks after flipping all', (tester) async {
      await pumpOpening(tester);
      FilledButton button() => tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Add to collection'),
      );
      expect(button().onPressed, isNull);

      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byKey(ValueKey('pack-card-$i')));
        await tester.pump(const Duration(milliseconds: 600));
      }

      expect(find.text('All cards revealed!'), findsOneWidget);
      expect(button().onPressed, isNotNull);
    });

    testWidgets('legendary cards glow gold, commons do not', (tester) async {
      expect(rarityGlow(Rarity.legendary), Colors.amberAccent);
      expect(rarityGlow(Rarity.common), isNull);
      expect(rarityGlow(Rarity.epic), isNot(rarityGlow(Rarity.rare)));
    });
  });

  group('ShopScreen', () {
    Future<ProviderContainer> pumpShop(WidgetTester tester) async {
      final connectivity = FakeConnectivityService();
      final container = ProviderContainer(
        overrides: [
          catalogProvider.overrideWith((ref) => catalog),
          sessionProvider.overrideWith(_FixedSession.new),
          redeemCodeSourceProvider.overrideWithValue(
            const DebugRedeemCodeSource(),
          ),
          packRandomProvider.overrideWithValue(Random(3)),
          connectivityServiceProvider.overrideWithValue(connectivity),
        ],
      );
      addTearDown(container.dispose);
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: ShopScreen()),
        ),
      );
      await pumpUntil(tester, find.text('Balance: 100 coins'));
      return container;
    }

    testWidgets('shows balance and price', (tester) async {
      await pumpShop(tester);

      expect(find.text('Balance: 100 coins'), findsOneWidget);
      expect(find.text('Price: 50 coins'), findsOneWidget);
    });

    testWidgets('Buy pack charges and opens the pack', (tester) async {
      await pumpShop(tester);

      await tester.tap(find.text('Buy pack'));
      await pumpUntil(tester, find.text('Tap a card to flip it'));

      expect(find.text('Tap a card to flip it'), findsOneWidget);
    });

    testWidgets('redeeming a coins code updates the balance', (tester) async {
      await pumpShop(tester);

      await tester.enterText(find.byType(TextField), 'coins50');
      await tester.tap(find.text('Redeem'));
      await pumpUntil(tester, find.text('Balance: 150 coins'));

      expect(find.text('Balance: 150 coins'), findsOneWidget);
      expect(find.textContaining('+50 coins'), findsOneWidget);
    });

    testWidgets('without connection buying and redeeming say it requires '
        'connection (RF-08)', (tester) async {
      final container = await pumpShop(tester);
      container.read(simulatedOfflineProvider.notifier).set(true);
      (container.read(connectivityServiceProvider) as FakeConnectivityService)
          .online = false;

      await tester.tap(find.text('Buy pack'));
      await pumpUntil(
        tester,
        find.text('Buying packs requires an internet connection.'),
      );
      expect(
        find.text('Buying packs requires an internet connection.'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField), 'COINS50');
      await tester.tap(find.text('Redeem'));
      await pumpUntil(
        tester,
        find.text('Redeeming codes requires an internet connection.'),
      );
      expect(
        find.text('Redeeming codes requires an internet connection.'),
        findsOneWidget,
      );
      expect(find.text('Balance: 100 coins'), findsOneWidget);
    });
  });
}
