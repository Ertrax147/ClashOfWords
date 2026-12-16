import 'package:clash_of_words/features/catalog/catalog_providers.dart';
import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/data/models/card_model.dart';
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

  final custom = <Map<String, dynamic>>[];

  @override
  Future<void> setActive(String cardId, {required bool active}) async =>
      saved[cardId] = CardOverride(active: active);

  @override
  Future<void> saveOverride(String cardId, CardOverride change) async =>
      saved[cardId] = (saved[cardId] ?? const CardOverride()).merge(change);

  @override
  Future<List<Map<String, dynamic>>> customCards() async => List.of(custom);

  @override
  Future<void> addCustomCard(Map<String, dynamic> card) async =>
      custom.add(card);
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
          final custom = await ref
              .watch(catalogAdminRepositoryProvider)
              .customCards();
          return CardCatalog([
            for (final entry in base.entries)
              entry.copyWith(active: overrides[entry.card.id]?.active),
            for (final json in custom)
              CardModel.fromJson(json).toEntry('assets/cards'),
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
    // Deja terminar la entrada escalonada de las cartas.
    await tester.pump(const Duration(seconds: 2));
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

  testWidgets('Edit opens the editor and saves the new name (CU-02)', (
    tester,
  ) async {
    final screen = await pumpScreen(tester);

    await tester.tap(find.byIcon(Icons.edit_outlined).first);
    await tester.pumpAndSettle();
    expect(find.text('Spanish translation'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('edit-name-field')),
      'Renamed Card',
    );
    await tester.enterText(
      find.byKey(const ValueKey('edit-translation-field')),
      'Carta renombrada',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save changes'));
    await tester.pumpAndSettle();

    final saved = screen.admin.saved.values.single;
    expect(saved.name, 'Renamed Card');
    expect(saved.translation, 'Carta renombrada');
    expect(find.text('Card saved.'), findsOneWidget);
  });

  testWidgets('an Initial Effect has no description field (CU-02)', (
    tester,
  ) async {
    await pumpScreen(tester);
    await tester.enterText(
      find.byKey(const ValueKey('cards-search-field')),
      'Recycle',
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.edit_outlined).first);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('edit-name-field')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('edit-translation-field')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('edit-audio-field')), findsOneWidget);
    expect(find.byKey(const ValueKey('edit-description-field')), findsNothing);
  });

  testWidgets('New card creates a Creature that shows in the list', (
    tester,
  ) async {
    final screen = await pumpScreen(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'New card'));
    await tester.pumpAndSettle();
    // Sin Initial Effect entre los tipos que se pueden crear.
    expect(find.text('Initial Effect'), findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('new-card-name')),
      'Mighty Pencil',
    );
    await tester.tap(find.byKey(const ValueKey('new-card-class')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Smart').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Create card'));
    await tester.pumpAndSettle();

    expect(screen.admin.custom.single['name'], 'Mighty Pencil');
    expect(screen.admin.custom.single['class'], 'Smart');
    expect(find.text('Card created.'), findsOneWidget);
    expect(find.textContaining('423 cards'), findsOneWidget);
  });

  testWidgets('New card explains what is missing', (tester) async {
    final screen = await pumpScreen(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'New card'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Create card'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a name.\nChoose a Class.'), findsOneWidget);
    expect(screen.admin.custom, isEmpty);
  });
}
