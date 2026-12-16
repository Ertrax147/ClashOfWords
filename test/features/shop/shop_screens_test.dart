import 'dart:math';

import 'package:clash_of_words/core/connectivity/connectivity_service.dart';
import 'package:clash_of_words/core/widgets/card_back.dart';
import 'package:clash_of_words/features/auth/auth_providers.dart';
import 'package:clash_of_words/features/auth/domain/app_user.dart';
import 'package:clash_of_words/features/catalog/catalog_providers.dart';
import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/match/presentation/widgets/card_view.dart';
import 'package:clash_of_words/features/shop/domain/redeem_code.dart';
import 'package:clash_of_words/features/shop/presentation/pack_opening_screen.dart';
import 'package:clash_of_words/features/shop/presentation/redeem_dialog.dart';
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

  /// Abre el sobre sellado con un toque (también se abre arrastrando la tira)
  /// y espera a que las cartas lleguen a su lugar.
  Future<void> tearOpen(WidgetTester tester) async {
    final pack = find.byKey(const ValueKey('pack-sealed'));
    if (pack.evaluate().isEmpty) return;
    await tester.tap(pack);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 3000));
  }

  /// Manda al costado la carta de arriba, ya revelada (espera la pausa de
  /// las raras).
  Future<void> flick(WidgetTester tester, int index) async {
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.tap(find.byKey(ValueKey('pack-card-$index')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  group('PackOpeningView', () {
    Future<void> pumpOpening(
      WidgetTester tester, {
      VoidCallback? onBuyAnother,
      VoidCallback? onDone,
    }) async {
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
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: PackOpeningView(
                  cardIds: ids,
                  onBuyAnother: onBuyAnother,
                  onDone: onDone ?? () {},
                ),
              ),
            ),
          ),
        ),
      );
      await pumpUntil(tester, find.byKey(const ValueKey('pack-sealed')));
    }

    Future<void> flip(WidgetTester tester, int index) async {
      await tearOpen(tester);
      await tester.tap(find.byKey(ValueKey('pack-card-$index')));
      // El primer frame arranca la animación; el segundo la termina.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    testWidgets('starts face down and flips on tap (CU-11)', (tester) async {
      await pumpOpening(tester);
      await tearOpen(tester);

      expect(find.byType(CardBackImage), findsNWidgets(3));
      expect(find.byType(CardView), findsNothing);

      await flip(tester, 0);

      expect(find.byType(CardBackImage), findsNWidgets(2));
      expect(find.byType(CardView), findsOneWidget);
    });

    testWidgets('shows the result and buttons once all are flipped', (
      tester,
    ) async {
      var again = 0;
      var done = 0;
      await pumpOpening(
        tester,
        onBuyAnother: () => again++,
        onDone: () => done++,
      );
      expect(find.text('Buy Another Pack'), findsNothing);
      expect(find.textContaining('PACK OPENED'), findsNothing);

      for (var i = 0; i < 3; i++) {
        await flip(tester, i);
        await flick(tester, i);
      }

      expect(find.textContaining('PACK OPENED SUCCESSFULLY!'), findsOneWidget);
      await tester.tap(find.text('Buy Another Pack'));
      await tester.tap(find.text('Done & Return to Deck'));
      expect(again, 1);
      expect(done, 1);
    });

    testWidgets('rarity glow colors', (tester) async {
      expect(rarityGlow(Rarity.legendary), Colors.amberAccent);
      expect(rarityGlow(Rarity.common), isNull);
      expect(rarityGlow(Rarity.epic), isNot(rarityGlow(Rarity.rare)));
    });
  });

  group('Shop and redeem dialogs', () {
    late FakeConnectivityService connectivity;

    Future<ProviderContainer> pumpDialog(
      WidgetTester tester,
      Widget dialog,
    ) async {
      connectivity = FakeConnectivityService();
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
          child: MaterialApp(home: Scaffold(body: dialog)),
        ),
      );
      await pumpUntil(tester, find.text('100 Coins'));
      return container;
    }

    Future<void> flipAll(WidgetTester tester) async {
      await tearOpen(tester);
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byKey(ValueKey('pack-card-$i')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await flick(tester, i);
      }
    }

    testWidgets('the shop shows title, balance, pack and price', (
      tester,
    ) async {
      await pumpDialog(tester, const ShopScreen());

      expect(find.text('Vocabulary Card Shop'), findsOneWidget);
      expect(find.text('Your Balance:'), findsOneWidget);
      expect(find.text('100 Coins'), findsOneWidget);
      expect(find.text('Vocabulary Booster Pack'), findsOneWidget);
      expect(find.textContaining('3 randomly selected words'), findsOneWidget);
      expect(find.text('Buy Pack for 50 Coins'), findsOneWidget);
    });

    testWidgets('buying shows the flip animation, then the result, and the '
        'balance goes 100 -> 50 -> 0', (tester) async {
      await pumpDialog(tester, const ShopScreen());

      await tester.tap(find.text('Buy Pack for 50 Coins'));
      await pumpUntil(tester, find.byKey(const ValueKey('pack-sealed')));
      expect(find.text('50 Coins'), findsOneWidget);
      expect(find.textContaining('PACK OPENED'), findsNothing);

      await flipAll(tester);
      expect(find.textContaining('PACK OPENED SUCCESSFULLY!'), findsOneWidget);

      await tester.tap(find.text('Buy Another Pack'));
      await pumpUntil(tester, find.text('0 Coins'));
      expect(find.text('0 Coins'), findsOneWidget);
      expect(find.byKey(const ValueKey('pack-sealed')), findsOneWidget);

      await flipAll(tester);
      await tester.tap(find.text('Buy Another Pack'));
      await pumpUntil(tester, find.text('Not enough coins to buy a pack.'));
      expect(find.text('Not enough coins to buy a pack.'), findsOneWidget);
      expect(find.text('0 Coins'), findsOneWidget);
    });

    testWidgets('without connection buying says it requires connection '
        '(RF-08)', (tester) async {
      await pumpDialog(tester, const ShopScreen());
      connectivity.online = false;

      await tester.tap(find.text('Buy Pack for 50 Coins'));
      await pumpUntil(
        tester,
        find.text('Buying packs requires an internet connection.'),
      );

      expect(
        find.text('Buying packs requires an internet connection.'),
        findsOneWidget,
      );
      expect(find.text('100 Coins'), findsOneWidget);
    });

    testWidgets('the redeem window claims a coins code', (tester) async {
      await pumpDialog(tester, const RedeemDialog());
      expect(find.text('Redeem Reward Code'), findsOneWidget);
      expect(find.textContaining('distributed by your teacher'), findsOne);

      await tester.enterText(find.byType(TextField), 'coins50');
      await tester.tap(find.text('Claim Reward'));
      await pumpUntil(tester, find.text('Reward claimed: +50 coins!'));

      expect(find.text('Reward claimed: +50 coins!'), findsOneWidget);
    });

    testWidgets('a pack code shows the cards flipping', (tester) async {
      await pumpDialog(tester, const RedeemDialog());

      await tester.enterText(find.byType(TextField), 'PACK1');
      await tester.tap(find.text('Claim Reward'));
      await pumpUntil(tester, find.byKey(const ValueKey('pack-sealed')));

      expect(find.byKey(const ValueKey('pack-sealed')), findsOneWidget);
      expect(find.text('Buy Another Pack'), findsNothing);
    });

    testWidgets('the redeem window says when a code is repeated or without '
        'connection', (tester) async {
      await pumpDialog(tester, const RedeemDialog());

      await tester.enterText(find.byType(TextField), 'ONCE');
      await tester.tap(find.text('Claim Reward'));
      await pumpUntil(tester, find.textContaining('Reward claimed'));
      // La ventana anima su alto al aparecer el aviso; el botón se puede
      // tocar cuando termina.
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(find.byType(TextField), 'ONCE');
      await tester.tap(find.text('Claim Reward'));
      await pumpUntil(tester, find.text('You already redeemed this code.'));
      expect(find.text('You already redeemed this code.'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 400));

      connectivity.online = false;
      await tester.enterText(find.byType(TextField), 'COINS50');
      await tester.tap(find.text('Claim Reward'));
      await pumpUntil(
        tester,
        find.text('Redeeming codes requires an internet connection.'),
      );
      expect(
        find.text('Redeeming codes requires an internet connection.'),
        findsOneWidget,
      );
    });
  });
}
