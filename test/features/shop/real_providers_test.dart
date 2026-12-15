import 'package:clash_of_words/core/connectivity/connectivity_service.dart';
import 'package:clash_of_words/features/auth/auth_providers.dart';
import 'package:clash_of_words/features/auth/domain/app_user.dart';
import 'package:clash_of_words/features/catalog/catalog_providers.dart';
import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/shop/shop_providers.dart';
import 'package:clash_of_words/features/shop/domain/shop_repository.dart';
import 'package:clash_of_words/features/shop/presentation/shop_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Session extends SessionController {
  @override
  Future<AppUser?> build() async =>
      const Student(id: 'id', username: 'ana', courseId: '');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Usan los proveedores reales (sin reemplazar la conexión ni el generador
  // al azar), como la app.
  Future<ProviderContainer> makeContainer() async {
    SharedPreferences.setMockInitialValues({});
    final catalog = await AssetCatalogRepository().loadCatalog();
    final container = ProviderContainer(
      overrides: [
        catalogProvider.overrideWith((ref) => catalog),
        sessionProvider.overrideWith(_Session.new),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('buying a pack works with the real providers and a real key', () async {
    final container = await makeContainer();

    final shop = await container.read(shopRepositoryProvider.future);
    final result = await shop.buyPack(idempotencyKey: newIdempotencyKey());

    expect(result.cardIds, hasLength(3));
    expect(result.coinsLeft, 50);
  });

  test('redeeming a code works with the real providers', () async {
    final container = await makeContainer();

    final shop = await container.read(shopRepositoryProvider.future);
    final result = await shop.redeemCode('COINS50');

    expect(result.coinsLeft, 150);
  });

  test('the debug switch makes buying and redeeming require connection',
      () async {
    final container = await makeContainer();
    final shop = await container.read(shopRepositoryProvider.future);

    container.read(simulatedOfflineProvider.notifier).set(true);

    for (final action in [
      () => shop.buyPack(idempotencyKey: newIdempotencyKey()),
      () => shop.redeemCode('COINS50'),
    ]) {
      await expectLater(
        action(),
        throwsA(
          isA<ShopException>().having(
            (e) => e.code,
            'code',
            serviceUnavailableCode,
          ),
        ),
      );
    }
  });
}
