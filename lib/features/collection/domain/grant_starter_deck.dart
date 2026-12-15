import '../../deck_builder/domain/deck_repository.dart';
import '../../deck_builder/domain/saved_deck.dart';
import '../../profile/domain/profile_repository.dart';
import 'collection_repository.dart';

/// Entrega el mazo inicial del motor, con las 100 coins que ya trae el
/// perfil nuevo, una sola vez por estudiante (RF-11).
///
/// Si [profiles] ya tiene marcado `starterDeckGranted`, no hace nada y
/// devuelve `null`: así se puede llamar en cada login sin repetir la entrega.
/// Si lo entrega, devuelve el mazo, para mostrarlo una vez ("Starter Loot").
Future<SavedDeck?> grantStarterDeckOnce({
  required ProfileRepository profiles,
  required CollectionRepository collection,
  required DeckRepository decks,
}) async {
  final profile = await profiles.load();
  if (profile.starterDeckGranted) return null;

  final deck = await collection.grantStarterDeck();
  await decks.save(deck);
  await decks.saveActiveId(deck.id);
  await profiles.markStarterDeckGranted();
  return deck;
}
