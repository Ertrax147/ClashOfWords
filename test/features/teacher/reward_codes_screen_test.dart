import 'package:clash_of_words/features/shop/data/local_redemption_ledger.dart';
import 'package:clash_of_words/features/teacher/codes/codes_providers.dart';
import 'package:clash_of_words/features/teacher/codes/data/local_reward_code_repository.dart';
import 'package:clash_of_words/features/teacher/codes/domain/reward_code.dart';
import 'package:clash_of_words/features/teacher/codes/domain/reward_code_repository.dart';
import 'package:clash_of_words/features/teacher/codes/domain/reward_spec.dart';
import 'package:clash_of_words/features/teacher/codes/presentation/reward_codes_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Falla la primera carga de códigos y después delega en [delegate].
class _FlakyRewardCodes implements RewardCodeRepository {
  _FlakyRewardCodes(this.delegate);

  final RewardCodeRepository delegate;
  bool _failed = false;

  @override
  Future<List<RewardCode>> list() async {
    if (!_failed) {
      _failed = true;
      throw StateError('temporary failure');
    }
    return delegate.list();
  }

  @override
  Future<RewardCode> create(RewardSpec spec) => delegate.create(spec);
}

double _fontSize(WidgetTester tester, String text) {
  final paragraph = tester.renderObject<RenderParagraph>(find.text(text));
  final size = paragraph.text.style?.fontSize;
  expect(size, isNotNull, reason: '"$text" has no resolved font size');
  return size!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalRewardCodeRepository repository;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    repository = LocalRewardCodeRepository();
  });

  Future<void> pumpScreen(
    WidgetTester tester, {
    RewardCodeRepository? fakeRepository,
  }) async {
    await tester.binding.setSurfaceSize(const Size(1000, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          rewardCodeRepositoryProvider.overrideWith(
            (ref) => fakeRepository ?? repository,
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: RewardCodesScreen())),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openDialog(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, 'New code'));
    await tester.pumpAndSettle();
  }

  testWidgets('each code shows how many times it was redeemed', (
    tester,
  ) async {
    final created = await repository.create(
      const RewardSpec(kind: RewardKind.coins, amount: 10, maxRedemptions: 3),
    );
    const ledger = LocalRedemptionLedger();
    await ledger.record(username: 'ana', code: created.code);
    await ledger.record(username: 'beto', code: created.code);

    await pumpScreen(tester);

    expect(find.text('Redeemed 2 of 3'), findsOneWidget);
  });

  testWidgets('creating a coins code lists it (AC-T010-1)', (tester) async {
    await pumpScreen(tester);
    expect(
      find.text('No reward codes yet. Create the first one.'),
      findsOneWidget,
    );

    await openDialog(tester);
    await tester.enterText(
      find.byKey(const ValueKey('reward-amount-field')),
      '250',
    );
    await tester.enterText(
      find.byKey(const ValueKey('reward-accounts-field')),
      '30',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Create code'));
    await tester.pumpAndSettle();

    final codes = await repository.list();
    expect(codes, hasLength(1));
    expect(codes.single.spec.kind, RewardKind.coins);
    expect(codes.single.spec.amount, 250);
    expect(find.text(codes.single.code), findsOneWidget);
    expect(find.text('250 coins · 30 accounts can redeem it'), findsOneWidget);
    expect(
      find.text('No reward codes yet. Create the first one.'),
      findsNothing,
    );
  });

  testWidgets('an envelope code hides the coin amount (AC-T010-1)', (
    tester,
  ) async {
    await pumpScreen(tester);

    await openDialog(tester);
    expect(find.byKey(const ValueKey('reward-amount-field')), findsOneWidget);
    await tester.tap(find.text('Envelope'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reward-amount-field')), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('reward-accounts-field')),
      '5',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Create code'));
    await tester.pumpAndSettle();

    final codes = await repository.list();
    expect(codes.single.spec.kind, RewardKind.envelope);
    expect(codes.single.spec.amount, 1);
    expect(find.text('1 envelope · 5 accounts can redeem it'), findsOneWidget);
  });

  testWidgets('zero accounts is rejected by validation (CU-15 5a)', (
    tester,
  ) async {
    await pumpScreen(tester);

    await openDialog(tester);
    await tester.enterText(
      find.byKey(const ValueKey('reward-accounts-field')),
      '0',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Create code'));
    await tester.pumpAndSettle();

    expect(find.text('Enter at least 1 account.'), findsOneWidget);
    // El diálogo sigue abierto y no se guardó nada.
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(await repository.list(), isEmpty);
  });

  testWidgets('zero coins is rejected by validation (CU-15 5a)', (
    tester,
  ) async {
    await pumpScreen(tester);

    await openDialog(tester);
    await tester.enterText(
      find.byKey(const ValueKey('reward-amount-field')),
      '0',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Create code'));
    await tester.pumpAndSettle();

    expect(
      find.text('Enter a number of coins greater than 0.'),
      findsOneWidget,
    );
    expect(await repository.list(), isEmpty);
  });

  testWidgets('a failed load shows an error and Try again reloads', (
    tester,
  ) async {
    await pumpScreen(tester, fakeRepository: _FlakyRewardCodes(repository));

    expect(find.text('Could not load the reward codes.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Could not load the reward codes.'), findsNothing);
    expect(
      find.text('No reward codes yet. Create the first one.'),
      findsOneWidget,
    );
  });

  testWidgets('helper, error and floating label are at least 14 sp (RNF-10)', (
    tester,
  ) async {
    await pumpScreen(tester);
    await openDialog(tester);

    expect(
      _fontSize(tester, 'How many accounts can redeem this code.'),
      greaterThanOrEqualTo(14.0),
    );

    await tester.enterText(
      find.byKey(const ValueKey('reward-accounts-field')),
      '5',
    );
    await tester.pump();
    expect(_fontSize(tester, 'Accounts'), greaterThanOrEqualTo(14.0));

    await tester.enterText(
      find.byKey(const ValueKey('reward-accounts-field')),
      '0',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Create code'));
    await tester.pumpAndSettle();
    expect(
      _fontSize(tester, 'Enter at least 1 account.'),
      greaterThanOrEqualTo(14.0),
    );
  });
}
