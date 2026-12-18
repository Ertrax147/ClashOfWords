import 'package:clash_of_words/core/supabase/api_error.dart';
import 'package:clash_of_words/features/shop/data/supabase_shop_repository.dart';
import 'package:clash_of_words/features/shop/domain/shop_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeShop implements ShopRepository {
  @override
  int get packPrice => 50;

  @override
  Future<PackResult> buyPack({required String idempotencyKey}) async =>
      const PackResult(cardIds: [], coinsLeft: 0);

  @override
  Future<RedeemResult> redeemCode(String code) async =>
      const RedeemResult(coins: 0, cardIds: [], coinsLeft: 0);
}

void main() {
  test('buyPack envia Idempotency-Key y mapea cartas y saldo', () async {
    String? sentKey;
    final repo = SupabaseShopRepository(
      localFallback: _FakeShop(),
      invokeFunction: (fn, body, {headers}) async {
        expect(fn, 'comprar-sobre');
        sentKey = headers?['Idempotency-Key'];
        return {
          'coins_restantes': 50,
          'cartas': [
            {'id': 'c1'},
            {'id': 'c2'},
            {'id': 'c3'},
          ],
        };
      },
    );

    final res = await repo.buyPack(idempotencyKey: 'uuid-123');
    expect(sentKey, 'uuid-123');
    expect(res.coinsLeft, 50);
    expect(res.cardIds, ['c1', 'c2', 'c3']);
  });

  test('redeemCode normaliza el codigo y mapea recompensa de coins', () async {
    String? sentCode;
    final repo = SupabaseShopRepository(
      localFallback: _FakeShop(),
      invokeFunction: (fn, body, {headers}) async {
        expect(fn, 'canjear-codigo');
        sentCode = body['codigo'] as String?;
        return {
          'tipo': 'coins',
          'coins_ganadas': 75,
          'coins_totales': 175,
        };
      },
    );

    final res = await repo.redeemCode('  cow-abc123  ');
    expect(sentCode, 'COW-ABC123');
    expect(res.coins, 75);
    expect(res.coinsLeft, 175);
    expect(res.cardIds, isEmpty);
  });

  test('mapea CODE_NOT_FOUND y CODE_EXHAUSTED a codeLimitReachedCode', () async {
    final repo = SupabaseShopRepository(
      localFallback: _FakeShop(),
      invokeFunction: (fn, body, {headers}) async {
        throw const ApiError(
          codigo: 'CODE_EXHAUSTED',
          mensaje: 'Sin cupos',
          statusCode: 409,
        );
      },
    );

    await expectLater(
      () => repo.redeemCode('COW-FULL'),
      throwsA(
        isA<ShopException>().having((e) => e.code, 'code', codeLimitReachedCode),
      ),
    );
  });
}
