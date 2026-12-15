import 'dart:math';

import 'package:clash_of_words/app.dart';
import 'package:clash_of_words/features/auth/auth_providers.dart';
import 'package:clash_of_words/features/auth/domain/app_user.dart';
import 'package:clash_of_words/features/catalog/catalog_providers.dart';
import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/deck_builder/deck_providers.dart';
import 'package:clash_of_words/features/deck_builder/domain/saved_deck.dart';
import 'package:clash_of_words/features/match/presentation/match_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_engine/game_engine.dart';

/// Sesión fija de estudiante, para no depender de `SharedPreferences`.
class _FixedSession extends SessionController {
  _FixedSession(this._user);

  final AppUser? _user;

  @override
  Future<AppUser?> build() async => _user;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardCatalog catalog;

  setUpAll(() async {
    catalog = await AssetCatalogRepository().loadCatalog();
  });

  /// Un contenedor con el catálogo y los mazos guardados ya resueltos, para
  /// que la pantalla no dependa de los assets ni de SharedPreferences.
  ProviderContainer containerWith({int seed = 7}) {
    final container = ProviderContainer(
      overrides: [
        catalogProvider.overrideWith((ref) => catalog),
        savedDecksProvider.overrideWith((ref) => const <SavedDeck>[]),
        activeDeckIdProvider.overrideWith((ref) => null),
        matchRandomProvider.overrideWithValue(Random(seed)),
        sessionProvider.overrideWith(
          () => _FixedSession(
            const Student(id: 'test-student', username: 'ana', courseId: ''),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  /// Pumps hasta que aparece [finder], sin `pumpAndSettle`, que se cuelga
  /// mientras el indicador de progreso gira.
  Future<void> pumpUntil(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 50 && finder.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets('the home menu offers both system difficulties (RF-15)', (
    tester,
  ) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: containerWith(),
        child: const ClashOfWordsApp(),
      ),
    );
    await pumpUntil(tester, find.text('Play vs System (Normal)'));

    expect(find.text('Play vs System (Easy)'), findsOneWidget);
    expect(find.text('Play vs System (Normal)'), findsOneWidget);
  });

  testWidgets('Play vs System (Normal) starts a match against the system', (
    tester,
  ) async {
    final container = containerWith();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const ClashOfWordsApp(),
      ),
    );
    await pumpUntil(tester, find.text('Play vs System (Normal)'));

    await tester.ensureVisible(find.text('Play vs System (Normal)'));
    await tester.tap(find.text('Play vs System (Normal)'));
    await tester.pump();

    final view = container.read(matchControllerProvider);
    expect(view, isNotNull);
    expect(view!.match.phase, MatchPhase.reveal);
    // El rival del nivel Normal arma su mazo con Items acordes a las Class de
    // sus Creatures.
    final cards = view.match
        .area(systemPlayer)
        .deck
        .map((card) => card.card)
        .toList();
    expect(cards.whereType<Creature>(), isNotEmpty);
    final classes = {
      for (final creature in cards.whereType<Creature>()) creature.cardClass,
    };
    for (final item in cards.whereType<Item>()) {
      expect(
        item.isUniversal || item.classes.any(classes.contains),
        isTrue,
        reason: 'Item ${item.name} does not suit its Creatures',
      );
    }
  });
}
