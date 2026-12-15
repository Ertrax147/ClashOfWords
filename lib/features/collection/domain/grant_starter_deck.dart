import '../../deck_builder/domain/deck_repository.dart';
import '../../profile/domain/profile_repository.dart';
import 'collection_repository.dart';

/// Entrega el mazo inicial del motor, con las 100 coins que ya trae el
/// perfil nuevo, una sola vez por estudiante (RF-11).
///
/// Si [profiles] ya tiene marcado `starterDeckGranted`, no hace nada: así se
/// puede llamar en cada login sin repetir la entrega.
Future<void> grantStarterDeckOnce({
  required ProfileRepository profiles,
  required CollectionRepository collection,
  required DeckRepository decks,
}) async {
  final profile = await profiles.load();
  if (profile.starterDeckGranted) return;

  final deck = await collection.grantStarterDeck();
  await decks.save(deck);
  await decks.saveActiveId(deck.id);
  await profiles.markStarterDeckGranted();
}
