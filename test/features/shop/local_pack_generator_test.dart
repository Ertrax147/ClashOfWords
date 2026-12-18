import 'dart:math';

import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/shop/data/local_pack_generator.dart';
import 'package:clash_of_words/features/shop/domain/pack_odds.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_engine/game_engine.dart';

Rarity? _rarityOf(GameCard card) => switch (card) {
  Creature(:final rarity) => rarity,
  Item(:final rarity) => rarity,
  Effect(:final rarity) => rarity,
  InitialEffect() => null,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardCatalog catalog;

  setUpAll(() async {
    catalog = await AssetCatalogRepository().loadCatalog();
  });

  test('a pack has 3 cards from the catalog (RF-12)', () {
    final generator = LocalPackGenerator(
      activeCards: catalog.activeCards,
      random: Random(1),
    );

    final pack = generator.openPack();

    expect(pack, hasLength(packSize));
    for (final id in pack) {
      expect(catalog.byId(id), isNotNull);
    }
  });

  test('rarity frequencies are close to 50/25/15/8/2 in 10000 packs', () {
    final generator = LocalPackGenerator(
      activeCards: catalog.activeCards,
      random: Random(42),
    );
    final counts = {for (final r in Rarity.values) r: 0};

    const packs = 10000;
    for (var i = 0; i < packs; i++) {
      for (final id in generator.openPack()) {
        counts[_rarityOf(catalog.byId(id)!.card)!] =
            counts[_rarityOf(catalog.byId(id)!.card)!]! + 1;
      }
    }

    final total = packs * packSize;
    for (final entry in PackOdds.standard.weights.entries) {
      expect(
        counts[entry.key]! / total,
        closeTo(entry.value, 0.01),
        reason: entry.key.name,
      );
    }
  });

  test('inactive cards never come out of a pack', () {
    final inactive = catalog.cards.whereType<Creature>().take(60).toList();
    final inactiveIds = {for (final card in inactive) card.id};
    final active = [
      for (final card in catalog.cards)
        if (!inactiveIds.contains(card.id)) card,
    ];
    final generator = LocalPackGenerator(
      activeCards: active,
      random: Random(7),
    );

    for (var i = 0; i < 5000; i++) {
      for (final id in generator.openPack()) {
        expect(inactiveIds, isNot(contains(id)));
      }
    }
  });

  test('the catalog flag active keeps inactive cards out of activeCards', () {
    final entries = catalog.entries.take(3).toList();
    final custom = CardCatalog([
      entries[0],
      CatalogEntry(
        card: entries[1].card,
        imageAsset: entries[1].imageAsset,
        active: false,
      ),
      entries[2],
    ]);

    expect(custom.activeCards.map((c) => c.id), [
      entries[0].card.id,
      entries[2].card.id,
    ]);
  });

  test('a rarity without active cards is skipped', () {
    final noLegendary = [
      for (final card in catalog.cards)
        if (_rarityOf(card) != Rarity.legendary) card,
    ];
    final generator = LocalPackGenerator(
      activeCards: noLegendary,
      random: Random(3),
    );

    for (var i = 0; i < 2000; i++) {
      for (final id in generator.openPack()) {
        expect(_rarityOf(catalog.byId(id)!.card), isNot(Rarity.legendary));
      }
    }
  });

  test('initial effects never come out of a pack', () {
    final generator = LocalPackGenerator(
      activeCards: catalog.activeCards,
      random: Random(9),
    );

    for (var i = 0; i < 2000; i++) {
      for (final id in generator.openPack()) {
        expect(catalog.byId(id)!.card, isNot(isA<InitialEffect>()));
      }
    }
  });
}
