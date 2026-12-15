import 'dart:math';

import 'package:clash_of_words/features/teacher/codes/data/local_reward_code_repository.dart';
import 'package:clash_of_words/features/teacher/codes/domain/reward_code_repository.dart';
import 'package:clash_of_words/features/teacher/codes/domain/reward_spec.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalRewardCodeRepository repository;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    repository = LocalRewardCodeRepository(random: Random(7));
  });

  group('create', () {
    test(
      'stores a coins code with its value and accounts, and lists it',
      () async {
        final created = await repository.create(
          const RewardSpec(
            kind: RewardKind.coins,
            amount: 150,
            maxRedemptions: 30,
          ),
        );

        expect(created.code, matches(RegExp(r'^COW-[A-Z2-9]{4}-[A-Z2-9]{4}$')));
        expect(created.spec.kind, RewardKind.coins);
        expect(created.spec.amount, 150);
        expect(created.spec.maxRedemptions, 30);
        expect(created.id, isNotEmpty);

        final codes = await repository.list();
        expect(codes, hasLength(1));
        expect(codes.single.code, created.code);
        expect(codes.single.id, created.id);
        expect(codes.single.spec.kind, RewardKind.coins);
        expect(codes.single.spec.amount, 150);
        expect(codes.single.spec.maxRedemptions, 30);
      },
    );

    test('stores an envelope code with one pack', () async {
      final created = await repository.create(
        const RewardSpec(
          kind: RewardKind.envelope,
          amount: 1,
          maxRedemptions: 5,
        ),
      );

      expect(created.spec.kind, RewardKind.envelope);
      expect(created.spec.amount, 1);
      final codes = await repository.list();
      expect(codes.single.spec.kind, RewardKind.envelope);
      expect(codes.single.spec.maxRedemptions, 5);
    });

    test('every generated code is unique', () async {
      final codes = <String>{};
      for (var index = 0; index < 50; index++) {
        final created = await repository.create(
          RewardSpec(
            kind: RewardKind.coins,
            amount: 10 + index,
            maxRedemptions: 1,
          ),
        );
        codes.add(created.code);
      }

      expect(codes, hasLength(50));
      final stored = await repository.list();
      expect(stored, hasLength(50));
      expect(stored.map((code) => code.code).toSet(), codes);
    });

    test('keeps the codes for a new repository instance', () async {
      final created = await repository.create(
        const RewardSpec(kind: RewardKind.coins, amount: 20, maxRedemptions: 2),
      );

      final reloaded = LocalRewardCodeRepository();
      final codes = await reloaded.list();
      expect(codes.single.code, created.code);
      expect(codes.single.spec.amount, 20);
    });

    test(
      'zero or negative accounts are rejected with VALIDATION_ERROR',
      () async {
        for (final accounts in [0, -3]) {
          await expectLater(
            repository.create(
              RewardSpec(
                kind: RewardKind.coins,
                amount: 100,
                maxRedemptions: accounts,
              ),
            ),
            throwsA(
              isA<RewardCodeException>().having(
                (error) => error.code,
                'code',
                validationErrorCode,
              ),
            ),
            reason: 'maxRedemptions $accounts must be rejected',
          );
        }
        expect(await repository.list(), isEmpty);
      },
    );

    test(
      'zero or negative reward amounts are rejected with VALIDATION_ERROR',
      () async {
        for (final amount in [0, -10]) {
          await expectLater(
            repository.create(
              RewardSpec(
                kind: RewardKind.coins,
                amount: amount,
                maxRedemptions: 5,
              ),
            ),
            throwsA(
              isA<RewardCodeException>().having(
                (error) => error.code,
                'code',
                validationErrorCode,
              ),
            ),
            reason: 'amount $amount must be rejected',
          );
        }
        expect(await repository.list(), isEmpty);
      },
    );

    test('a failed write is reported as STORAGE_ERROR', () async {
      final failing = LocalRewardCodeRepository(write: (_, _) async => false);

      await expectLater(
        failing.create(
          const RewardSpec(
            kind: RewardKind.coins,
            amount: 100,
            maxRedemptions: 5,
          ),
        ),
        throwsA(
          isA<RewardCodeException>().having(
            (error) => error.code,
            'code',
            storageErrorCode,
          ),
        ),
      );
      expect(await failing.list(), isEmpty);
    });
  });
}
