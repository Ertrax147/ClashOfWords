import 'package:clash_of_words/features/auth/auth_providers.dart';
import 'package:clash_of_words/features/collection/collection_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the starter deck is granted once per account across sign out/in', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final session = container.read(sessionProvider.notifier);
    await container.read(sessionProvider.future);

    Future<int> grantedCards() async {
      final collection = await container.read(collectionProvider.future);
      return collection.copies.keys.fold<int>(0, (sum, id) => sum + collection.copiesOf(id));
    }

    await session.signInStudent('ana');
    final first = await container.read(starterDeckGrantProvider.future);
    expect(first, isNotNull);
    final cardsAfterFirst = await grantedCards();
    expect(cardsAfterFirst, greaterThan(0));

    // Cerrar sesión: no se entrega nada a nadie.
    await session.signOut();
    expect(await container.read(starterDeckGrantProvider.future), isNull);

    // Volver a entrar con el mismo usuario: no hay otro Starter Loot ni
    // cartas duplicadas.
    await session.signInStudent('ana');
    expect(await container.read(starterDeckGrantProvider.future), isNull);
    expect(await grantedCards(), cardsAfterFirst);

    // Otro estudiante sí recibe el suyo.
    await session.signOut();
    await session.signInStudent('beto');
    expect(await container.read(starterDeckGrantProvider.future), isNotNull);
  });
}
