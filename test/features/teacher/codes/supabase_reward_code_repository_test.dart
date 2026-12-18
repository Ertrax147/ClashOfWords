import 'package:clash_of_words/features/teacher/codes/data/supabase_reward_code_repository.dart';
import 'package:clash_of_words/features/teacher/codes/domain/reward_code.dart';
import 'package:clash_of_words/features/teacher/codes/domain/reward_code_repository.dart';
import 'package:clash_of_words/features/teacher/codes/domain/reward_spec.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeRewardCodes implements RewardCodeRepository {
  @override
  Future<RewardCode> create(RewardSpec spec) async => RewardCode(
    id: 'local',
    code: 'LOCAL-1',
    spec: spec,
    createdAt: DateTime(2026, 12, 16),
  );

  @override
  Future<List<RewardCode>> list() async => const [];
}

void main() {
  test('create invoca generar-codigo y mapea la respuesta de coins', () async {
    Map<String, dynamic>? sentBody;
    final repo = SupabaseRewardCodeRepository(
      localFallback: _FakeRewardCodes(),
      invokeFunction: (fn, body) async {
        expect(fn, 'generar-codigo');
        sentBody = body;
        return {
          'codigo': {
            'codigo': 'COW-ABC123',
            'tipo': 'coins',
            'cantidad_coins': 50,
            'max_canjes': 10,
            'creado_en': '2026-12-16T20:00:00.000Z',
          },
        };
      },
    );

    final result = await repo.create(
      const RewardSpec(kind: RewardKind.coins, amount: 50, maxRedemptions: 10),
    );
    expect(sentBody?['tipo'], 'coins');
    expect(sentBody?['cantidad_coins'], 50);
    expect(sentBody?['max_canjes'], 10);
    expect(result.code, 'COW-ABC123');
    expect(result.spec.kind, RewardKind.coins);
    expect(result.spec.amount, 50);
    expect(result.spec.maxRedemptions, 10);
  });

  test('create lanza VALIDATION_ERROR si amount o maxRedemptions es <= 0', () async {
    final repo = SupabaseRewardCodeRepository(
      localFallback: _FakeRewardCodes(),
    );

    await expectLater(
      () => repo.create(
        const RewardSpec(kind: RewardKind.coins, amount: 0, maxRedemptions: 5),
      ),
      throwsA(
        isA<RewardCodeException>().having((e) => e.code, 'code', validationErrorCode),
      ),
    );
  });

  test('list mapea filas devueltas por Supabase', () async {
    final repo = SupabaseRewardCodeRepository(
      localFallback: _FakeRewardCodes(),
      fetchList: () async => [
        {
          'codigo': 'COW-ENV001',
          'tipo': 'sobre',
          'cantidad_coins': null,
          'max_canjes': 3,
          'creado_en': '2026-12-16T21:00:00.000Z',
        },
      ],
    );

    final items = await repo.list();
    expect(items, hasLength(1));
    expect(items.first.code, 'COW-ENV001');
    expect(items.first.spec.kind, RewardKind.envelope);
    expect(items.first.spec.maxRedemptions, 3);
  });
}
