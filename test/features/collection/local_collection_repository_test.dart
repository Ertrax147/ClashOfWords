import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/collection/data/local_collection_repository.dart';
import 'package:clash_of_words/features/collection/domain/collection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardCatalog catalog;

  setUpAll(() async {
    catalog = await AssetCatalogRepository().loadCatalog();
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('addCards sums copies of the same card (CU-10)', () async {
    final repo = LocalCollectionRepository(username: 'ana', catalog: catalog);
    final cardId = catalog.cards.first.id;

    await repo.addCards([cardId, cardId], CardOrigin.pack);
    await repo.addCards([cardId], CardOrigin.trade);

    final collection = await repo.load();
    expect(collection.copiesOf(cardId), 3);
  });

  test('keeps collections separate per username', () async {
    final ana = LocalCollectionRepository(username: 'ana', catalog: catalog);
    final beto = LocalCollectionRepository(
      username: 'beto',
      catalog: catalog,
    );
    final cardId = catalog.cards.first.id;

    await ana.addCards([cardId], CardOrigin.pack);

    expect((await ana.load()).copiesOf(cardId), 1);
    expect((await beto.load()).copiesOf(cardId), 0);
  });
}
