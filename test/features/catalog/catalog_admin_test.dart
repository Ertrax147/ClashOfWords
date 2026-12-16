import 'dart:math';

import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/data/local_catalog_admin_repository.dart';
import 'package:clash_of_words/features/catalog/data/overridden_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/deck_builder/domain/saved_deck.dart';
import 'package:clash_of_words/features/shop/data/local_pack_generator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_engine/game_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const admin = LocalCatalogAdminRepository();
  final repository = OverriddenCatalogRepository(
    base: AssetCatalogRepository(),
    admin: admin,
  );

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<CardCatalog> load() => repository.loadCatalog();

  test('every card is active until the teacher disables one', () async {
    final catalog = await load();

    expect(catalog.inactiveIds, isEmpty);
    expect(catalog.activeCards, hasLength(catalog.cards.length));
  });

  test('disabling and enabling a card is saved and reloaded (CU-02)', () async {
    final first = (await load()).entries.first.card.id;

    await admin.setActive(first, active: false);
    expect((await load()).byId(first)!.active, isFalse);
    expect((await load()).inactiveIds, {first});

    await admin.setActive(first, active: true);
    expect((await load()).byId(first)!.active, isTrue);
    expect((await load()).inactiveIds, isEmpty);
  });

  test('a disabled card never comes out of 10,000 packs', () async {
    final catalog = await load();
    final disabled = [
      for (final entry in catalog.entries)
        if (entry.card is Creature) entry.card.id,
    ].take(40).toSet();
    for (final id in disabled) {
      await admin.setActive(id, active: false);
    }
    final generator = LocalPackGenerator(
      activeCards: (await load()).activeCards,
      random: Random(11),
    );

    final seen = <String>{};
    for (var i = 0; i < 10000; i++) {
      seen.addAll(generator.openPack());
    }

    expect(seen.intersection(disabled), isEmpty);
    expect(seen, isNotEmpty);
  });

  test('a deck with a disabled card is invalid (CARD_INACTIVE)', () async {
    final catalog = await load();
    final creatures = catalog.cardsOf<Creature>().take(20).toList();
    final effect = catalog.cardsOf<InitialEffect>().first;
    final deck = SavedDeck(
      id: 'd1',
      copies: {for (final c in creatures) c.id: 1},
      initialEffectId: effect.id,
    );
    expect(deck.issuesIn(catalog), isEmpty);

    await admin.setActive(creatures[5].id, active: false);
    final after = await load();

    final issues = deck.issuesIn(after);
    expect(issues.single, isA<InactiveCard>());
    expect((issues.single as InactiveCard).card.id, creatures[5].id);
    expect(deck.hasInactiveCards(after), isTrue);

    await admin.setActive(creatures[5].id, active: true);
    expect(deck.issuesIn(await load()), isEmpty);
  });
}
