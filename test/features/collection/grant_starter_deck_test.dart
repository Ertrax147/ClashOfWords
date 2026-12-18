import 'dart:math';

import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/collection/data/local_collection_repository.dart';
import 'package:clash_of_words/features/collection/domain/collection.dart';
import 'package:clash_of_words/features/collection/domain/collection_repository.dart';
import 'package:clash_of_words/features/collection/domain/grant_starter_deck.dart';
import 'package:clash_of_words/features/deck_builder/data/shared_prefs_deck_repository.dart';
import 'package:clash_of_words/features/deck_builder/domain/deck_repository.dart';
import 'package:clash_of_words/features/deck_builder/domain/saved_deck.dart';
import 'package:clash_of_words/features/profile/data/shared_prefs_profile_repository.dart';
import 'package:clash_of_words/features/profile/domain/player_profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_engine/game_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardCatalog catalog;

  setUpAll(() async {
    catalog = await AssetCatalogRepository().loadCatalog();
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'grants a 22-card starter deck that passes validateDeck, as the active '
    'deck, with the 100 coins already on the profile (RF-11)',
    () async {
      const profiles = SharedPrefsProfileRepository(username: 'ana');
      final collection = LocalCollectionRepository(
        username: 'ana',
        catalog: catalog,
        random: Random(1),
      );
      const decks = SharedPrefsDeckRepository();

      await grantStarterDeckOnce(
        profiles: profiles,
        collection: collection,
        decks: decks,
      );

      final activeId = await decks.loadActiveId();
      expect(activeId, isNotNull);
      final saved = (await decks.loadAll()).single;
      expect(saved.id, activeId);
      expect(saved.cardCount, starterCardsPerType * 3);
      expect(saved.cardCount + 1, 22);
      expect(
        validateDeck(
          cards: saved.cardsIn(catalog),
          initialEffect: saved.initialEffectIn(catalog),
        ),
        isEmpty,
      );

      final profile = await profiles.load();
      expect(profile.starterDeckGranted, isTrue);
      expect(profile.coins, initialCoinsBalance);
    },
  );

  test('grants the starter deck only once', () async {
    const profiles = SharedPrefsProfileRepository(username: 'ana');
    final collection = LocalCollectionRepository(
      username: 'ana',
      catalog: catalog,
      random: Random(1),
    );
    const decks = SharedPrefsDeckRepository();

    await grantStarterDeckOnce(
      profiles: profiles,
      collection: collection,
      decks: decks,
    );
    final firstDeck = (await decks.loadAll()).single;
    final copiesAfterFirstGrant = firstDeck.copies.values.fold(
      0,
      (sum, count) => sum + count,
    );

    await grantStarterDeckOnce(
      profiles: profiles,
      collection: collection,
      decks: decks,
    );

    // Un segundo llamado no agrega un mazo nuevo ni repite las copias.
    expect(await decks.loadAll(), hasLength(1));
    final totalCopies = (await collection.load()).copies.values.fold(
      0,
      (sum, perOrigin) => sum + perOrigin.values.fold(0, (a, b) => a + b),
    );
    expect(totalCopies, copiesAfterFirstGrant + 1);
  });

  test('skips the Starter Loot when the server already granted it, for '
      'example after reinstalling the app (RF-11)', () async {
    const profiles = SharedPrefsProfileRepository(username: 'criss');
    const decks = SharedPrefsDeckRepository(username: 'criss');

    final granted = await grantStarterDeckOnce(
      profiles: profiles,
      collection: _AlreadyGrantedCollection(),
      decks: decks,
    );

    expect(granted, isNull);
    expect(await decks.loadAll(), isEmpty);
    expect((await profiles.load()).starterDeckGranted, isTrue);
  });

  test('a deck that cannot be saved does not block the grant (RF-11)', () async {
    const profiles = SharedPrefsProfileRepository(username: 'carlos');
    final collection = LocalCollectionRepository(
      username: 'carlos',
      catalog: catalog,
      random: Random(1),
    );

    final granted = await grantStarterDeckOnce(
      profiles: profiles,
      collection: collection,
      decks: _FailingDecks(),
    );

    expect(granted, isNotNull);
    expect((await profiles.load()).starterDeckGranted, isTrue);
  });
}

/// Mazos cuyo guardado falla, como `guardar-mazo` con CARD_NOT_OWNED.
class _FailingDecks implements DeckRepository {
  @override
  Future<void> save(SavedDeck deck) async =>
      throw const DeckException('CARD_NOT_OWNED', 'Not in your collection');

  @override
  Future<void> saveActiveId(String? id) async {}

  @override
  Future<List<SavedDeck>> loadAll() async => const [];

  @override
  Future<String?> loadActiveId() async => null;

  @override
  Future<void> delete(String id) async {}
}

/// Colección cuyo servidor responde `ya_entregado: true` (API-11).
class _AlreadyGrantedCollection implements CollectionRepository {
  @override
  Future<SavedDeck> grantStarterDeck() async =>
      throw const StarterDeckAlreadyGranted();

  @override
  Future<Collection> load() async => const Collection(copies: {});

  @override
  Future<void> addCards(List<String> cardIds, CardOrigin origin) async {}

  @override
  Future<void> removeCards(List<String> cardIds) async {}
}
