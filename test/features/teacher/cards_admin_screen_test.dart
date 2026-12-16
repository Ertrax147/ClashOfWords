import 'package:clash_of_words/features/catalog/catalog_providers.dart';
import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/catalog/domain/catalog_admin_repository.dart';
import 'package:clash_of_words/features/teacher/cards/presentation/cards_admin_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Cambios del profesor en memoria, sin SharedPreferences.
class _MemoryAdmin implements CatalogAdminRepository {
  final saved = <String, CardOverride>{};

  @override
  Future<Map<String, CardOverride>> overrides() async => Map.of(saved);

  @override
  Future<void> setActive(String cardId, {required bool active}) async =>
      saved[cardId] = CardOverride(active: active);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardCatalog base;

  setUpAll(() async {
    base = await AssetCatalogRepository().loadCatalog();
  });

  Future<({ProviderContainer container, _MemoryAdmin admin})> pumpScreen(
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final admin = _MemoryAdmin();
    final container = ProviderContainer(
      overrides: [
        catalogAdminRepositoryProvider.overrideWithValue(admin),
        catalogProvider.overrideWith((ref) async {
          final overrides = await ref
              .watch(catalogAdminRepositoryProvider)
              .overrides();
          return CardCatalog([
            for (final entry in base.entries)
              entry.copyWith(active: overrides[entry.card.id]?.active),
          ]);
        }),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: CardsAdminScreen())),
      ),
    );
    await tester.pump();
    await tester.pump();
    return (container: container, admin: admin);
  }

  testWidgets('lists the cards with a count and no disabled ones', (
    tester,
  ) async {
    await pumpScreen(tester);

    expect(find.text('Cards'), findsOneWidget);
    expect(find.textContaining('0 disabled'), findsOneWidget);
    expect(find.byType(Switch), findsWidgets);
  });

  testWidgets('disabling a card saves it and shows it as Disabled (CU-02)', (
    tester,
  ) async {
    final screen = await pumpScreen(tester);
    final firstSwitch = find.byType(Switch).first;
    expect(tester.widget<Switch>(firstSwitch).value, isTrue);

    await tester.tap(firstSwitch);
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('1 disabled'), findsOneWidget);
    expect(find.text('Disabled'), findsWidgets);
    expect(screen.admin.saved.values.single.active, isFalse);

    // Se vuelve a activar con el mismo interruptor.
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('0 disabled'), findsOneWidget);
    expect(screen.admin.saved.values.single.active, isTrue);
  });

  testWidgets('the Disabled filter lists only the disabled cards', (
    tester,
  ) async {
    await pumpScreen(tester);
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    await tester.pump();

    await tester.tap(find.text('All cards'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Disabled').last);
    await tester.pumpAndSettle();

    expect(find.byType(Switch), findsOneWidget);
  });
}
