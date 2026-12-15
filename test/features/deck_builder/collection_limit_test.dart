import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/collection/domain/collection.dart';
import 'package:clash_of_words/features/deck_builder/domain/collection_limit.dart';
import 'package:clash_of_words/features/deck_builder/domain/saved_deck.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_engine/game_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardCatalog catalog;

  setUpAll(() async {
    catalog = await AssetCatalogRepository().loadCatalog();
  });

  test('cannot add a card that is not in the collection (RF-03, CU-05)', () {
    final card = catalog.cards.whereType<Creature>().first;
    const deck = SavedDeck(id: 'd');
    const collection = Collection();

    expect(explainCollectionLimit(card, deck, collection), isNotNull);
  });

  test('cannot add more copies than the collection has', () {
    final card = catalog.cards.whereType<Creature>().first;
    final collection = const Collection().withAdded(
      [card.id, card.id],
      CardOrigin.pack,
    );
    final deckWithTwo = SavedDeck(id: 'd', copies: {card.id: 2});

    expect(explainCollectionLimit(card, deckWithTwo, collection), isNotNull);
  });

  test('can add up to the copies the collection has', () {
    final card = catalog.cards.whereType<Creature>().first;
    final collection = const Collection().withAdded(
      [card.id, card.id],
      CardOrigin.pack,
    );
    final deckWithOne = SavedDeck(id: 'd', copies: {card.id: 1});

    expect(explainCollectionLimit(card, deckWithOne, collection), isNull);
  });

  test('owning an Initial Effect once is enough to pick it', () {
    final effect = catalog.cards.whereType<InitialEffect>().first;
    final collection = const Collection().withAdded(
      [effect.id],
      CardOrigin.starterDeck,
    );
    const deck = SavedDeck(id: 'd');

    expect(explainCollectionLimit(effect, deck, collection), isNull);
  });
}
