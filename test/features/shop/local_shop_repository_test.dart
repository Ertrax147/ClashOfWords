import 'dart:math';

import 'package:clash_of_words/core/connectivity/connectivity_service.dart';
import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/collection/data/local_collection_repository.dart';
import 'package:clash_of_words/features/profile/data/shared_prefs_profile_repository.dart';
import 'package:clash_of_words/features/profile/domain/player_profile.dart';
import 'package:clash_of_words/features/shop/data/local_pack_generator.dart';
import 'package:clash_of_words/features/shop/data/local_shop_repository.dart';
import 'package:clash_of_words/features/shop/domain/redeem_code.dart';
import 'package:clash_of_words/features/shop/domain/shop_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Codes implements RedeemCodeSource {
  const _Codes();

  @override
  Future<RedeemCode?> find(String code) async => switch (code) {
    'COINS' => const RedeemCode(code: 'COINS', coins: 30),
    'PACK' => const RedeemCode(code: 'PACK', packs: 2),
    'TWICE' => const RedeemCode(code: 'TWICE', coins: 5, maxRedemptions: 2),
    _ => null,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardCatalog catalog;
  late FakeConnectivityService connectivity;

  setUpAll(() async {
    catalog = await AssetCatalogRepository().loadCatalog();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    connectivity = FakeConnectivityService();
  });

  LocalShopRepository shopFor(String username) => LocalShopRepository(
    username: username,
    profiles: SharedPrefsProfileRepository(username: username),
    collection: LocalCollectionRepository(username: username, catalog: catalog),
    generator: LocalPackGenerator(
      activeCards: catalog.activeCards,
      random: Random(5),
    ),
    connectivity: connectivity,
    codes: const _Codes(),
  );

  Future<int> coinsOf(String username) async =>
      (await SharedPrefsProfileRepository(username: username).load()).coins;

  Future<int> cardsOf(String username) async {
    final collection = await LocalCollectionRepository(
      username: username,
      catalog: catalog,
    ).load();
    return collection.copies.keys.fold<int>(
      0,
      (sum, id) => sum + collection.copiesOf(id),
    );
  }

  group('buyPack (CU-11)', () {
    test('charges the price and adds 3 cards to the collection', () async {
      final shop = shopFor('ana');

      final result = await shop.buyPack(idempotencyKey: 'k1');

      expect(result.cardIds, hasLength(3));
      expect(result.coinsLeft, initialCoinsBalance - shop.packPrice);
      expect(await coinsOf('ana'), initialCoinsBalance - shop.packPrice);
      expect(await cardsOf('ana'), 3);
    });

    test('insufficient coins charge nothing and add nothing', () async {
      final shop = shopFor('ana');
      await shop.buyPack(idempotencyKey: 'k1');
      await shop.buyPack(idempotencyKey: 'k2');
      expect(await coinsOf('ana'), 0);

      await expectLater(
        shop.buyPack(idempotencyKey: 'k3'),
        throwsA(
          isA<ShopException>().having(
            (e) => e.code,
            'code',
            insufficientCoinsCode,
          ),
        ),
      );

      expect(await coinsOf('ana'), 0);
      expect(await cardsOf('ana'), 6);
    });

    test('the same idempotency key does not charge twice', () async {
      final shop = shopFor('ana');

      final first = await shop.buyPack(idempotencyKey: 'same');
      final second = await shop.buyPack(idempotencyKey: 'same');

      expect(second.cardIds, first.cardIds);
      expect(await coinsOf('ana'), initialCoinsBalance - shop.packPrice);
      expect(await cardsOf('ana'), 3);
    });

    test('two simultaneous purchases with one key charge once', () async {
      final shop = shopFor('ana');

      final results = await Future.wait([
        shop.buyPack(idempotencyKey: 'same'),
        shop.buyPack(idempotencyKey: 'same'),
      ]);

      expect(results[0].cardIds, results[1].cardIds);
      expect(await coinsOf('ana'), initialCoinsBalance - shop.packPrice);
    });

    test('without connection it fails and charges nothing (RF-08)', () async {
      connectivity.online = false;
      final shop = shopFor('ana');

      await expectLater(
        shop.buyPack(idempotencyKey: 'k1'),
        throwsA(
          isA<ShopException>().having(
            (e) => e.code,
            'code',
            serviceUnavailableCode,
          ),
        ),
      );

      expect(await coinsOf('ana'), initialCoinsBalance);
      expect(await cardsOf('ana'), 0);
    });
  });

  group('redeemCode (CU-12)', () {
    test('adds the coins of the code and ignores case and spaces', () async {
      final result = await shopFor('ana').redeemCode('  coins ');

      expect(result.coins, 30);
      expect(result.coinsLeft, initialCoinsBalance + 30);
      expect(await coinsOf('ana'), initialCoinsBalance + 30);
    });

    test('a pack code adds its cards without charging coins', () async {
      final result = await shopFor('ana').redeemCode('PACK');

      expect(result.cardIds, hasLength(6));
      expect(await cardsOf('ana'), 6);
      expect(await coinsOf('ana'), initialCoinsBalance);
    });

    test('an account can redeem a code only once', () async {
      final shop = shopFor('ana');
      await shop.redeemCode('COINS');

      await expectLater(
        shop.redeemCode('COINS'),
        throwsA(
          isA<ShopException>().having(
            (e) => e.code,
            'code',
            codeAlreadyRedeemedCode,
          ),
        ),
      );
      expect(await coinsOf('ana'), initialCoinsBalance + 30);
    });

    test('another account can still redeem it', () async {
      await shopFor('ana').redeemCode('COINS');

      await shopFor('beto').redeemCode('COINS');

      expect(await coinsOf('beto'), initialCoinsBalance + 30);
    });

    test('respects the redemption limit', () async {
      await shopFor('ana').redeemCode('TWICE');
      await shopFor('beto').redeemCode('TWICE');

      await expectLater(
        shopFor('carla').redeemCode('TWICE'),
        throwsA(
          isA<ShopException>().having(
            (e) => e.code,
            'code',
            codeLimitReachedCode,
          ),
        ),
      );
      expect(await coinsOf('carla'), initialCoinsBalance);
    });

    test('an unknown code is rejected', () async {
      await expectLater(
        shopFor('ana').redeemCode('NOPE'),
        throwsA(isA<ShopException>()),
      );
    });

    test('without connection it fails and redeems nothing (RF-08)', () async {
      connectivity.online = false;

      await expectLater(
        shopFor('ana').redeemCode('COINS'),
        throwsA(
          isA<ShopException>().having(
            (e) => e.code,
            'code',
            serviceUnavailableCode,
          ),
        ),
      );

      connectivity.online = true;
      await shopFor('ana').redeemCode('COINS');
      expect(await coinsOf('ana'), initialCoinsBalance + 30);
    });
  });
}
