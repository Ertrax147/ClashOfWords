import 'dart:math';

import 'package:clash_of_words/core/connectivity/connectivity_service.dart';
import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/collection/data/local_collection_repository.dart';
import 'package:clash_of_words/features/profile/data/shared_prefs_profile_repository.dart';
import 'package:clash_of_words/features/profile/domain/player_profile.dart';
import 'package:clash_of_words/features/shop/data/local_pack_generator.dart';
import 'package:clash_of_words/features/shop/data/local_redemption_ledger.dart';
import 'package:clash_of_words/features/shop/data/local_shop_repository.dart';
import 'package:clash_of_words/features/shop/domain/shop_repository.dart';
import 'package:clash_of_words/features/teacher/codes/data/local_reward_code_repository.dart';
import 'package:clash_of_words/features/teacher/codes/data/teacher_redeem_code_source.dart';
import 'package:clash_of_words/features/teacher/codes/domain/reward_spec.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardCatalog catalog;
  late LocalRewardCodeRepository rewards;
  const ledger = LocalRedemptionLedger();

  setUpAll(() async {
    catalog = await AssetCatalogRepository().loadCatalog();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    rewards = LocalRewardCodeRepository();
  });

  LocalShopRepository shopFor(String username) => LocalShopRepository(
    username: username,
    profiles: SharedPrefsProfileRepository(username: username),
    collection: LocalCollectionRepository(username: username, catalog: catalog),
    generator: LocalPackGenerator(
      activeCards: catalog.activeCards,
      random: Random(3),
    ),
    connectivity: FakeConnectivityService(),
    codes: TeacherRedeemCodeSource(rewards),
    ledger: ledger,
  );

  Future<int> coinsOf(String username) async =>
      (await SharedPrefsProfileRepository(username: username).load()).coins;

  test('a coins code from the teacher panel gives its coins', () async {
    final created = await rewards.create(
      const RewardSpec(kind: RewardKind.coins, amount: 75, maxRedemptions: 3),
    );

    final result = await shopFor('ana').redeemCode(created.code);

    expect(result.coins, 75);
    expect(await coinsOf('ana'), initialCoinsBalance + 75);
  });

  test('case and spaces do not matter', () async {
    final created = await rewards.create(
      const RewardSpec(kind: RewardKind.coins, amount: 10, maxRedemptions: 1),
    );
    final typed = '  ${created.code.toLowerCase().replaceAll('-', ' - ')} ';

    final result = await shopFor('ana').redeemCode(typed);

    expect(result.coins, 10);
  });

  test('an envelope code gives a pack of 3 cards', () async {
    final created = await rewards.create(
      const RewardSpec(
        kind: RewardKind.envelope,
        amount: 1,
        maxRedemptions: 1,
      ),
    );

    final result = await shopFor('ana').redeemCode(created.code);

    expect(result.cardIds, hasLength(3));
    expect(result.coins, 0);
    expect(await coinsOf('ana'), initialCoinsBalance);
  });

  test('the same account cannot redeem a code twice', () async {
    final created = await rewards.create(
      const RewardSpec(kind: RewardKind.coins, amount: 10, maxRedemptions: 5),
    );
    final shop = shopFor('ana');
    await shop.redeemCode(created.code);

    await expectLater(
      shop.redeemCode(created.code),
      throwsA(
        isA<ShopException>().having(
          (e) => e.code,
          'code',
          codeAlreadyRedeemedCode,
        ),
      ),
    );
    expect(await coinsOf('ana'), initialCoinsBalance + 10);
  });

  test('stops after the number of accounts the teacher chose', () async {
    final created = await rewards.create(
      const RewardSpec(kind: RewardKind.coins, amount: 10, maxRedemptions: 2),
    );
    await shopFor('ana').redeemCode(created.code);
    await shopFor('beto').redeemCode(created.code);

    await expectLater(
      shopFor('carla').redeemCode(created.code),
      throwsA(
        isA<ShopException>().having(
          (e) => e.code,
          'code',
          codeLimitReachedCode,
        ),
      ),
    );
    expect(await ledger.countOf(created.code), 2);
    expect(await coinsOf('carla'), initialCoinsBalance);
  });

  test('a mistyped code is rejected and counts nothing', () async {
    final created = await rewards.create(
      const RewardSpec(kind: RewardKind.coins, amount: 10, maxRedemptions: 2),
    );
    final wrong = created.code.replaceFirst(RegExp(r'.$'), '#');

    await expectLater(
      shopFor('ana').redeemCode(wrong),
      throwsA(isA<ShopException>()),
    );
    expect(await ledger.countOf(created.code), 0);
  });
}
