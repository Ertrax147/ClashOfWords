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

  // Si ya hay una entrega en curso para este estudiante, se espera a que
  // termine y no se entrega otra (evita cartas duplicadas).
  final running = _inFlight[profile.username];
  if (running != null) {
    await running;
    return null;
  }
  final grant = _grant(profiles, collection, decks);
  _inFlight[profile.username] = grant;
  try {
    return await grant;
  } finally {
    _inFlight.remove(profile.username);
  }
}

final _inFlight = <String, Future<SavedDeck?>>{};

Future<SavedDeck?> _grant(
  ProfileRepository profiles,
  CollectionRepository collection,
  DeckRepository decks,
) async {
  final SavedDeck deck;
  try {
    deck = await collection.grantStarterDeck();
  } on StarterDeckAlreadyGranted {
    // El servidor ya se lo había entregado: se recuerda en la tablet y no se
    // guarda otro mazo inicial ni se muestra el Starter Loot.
    await profiles.markStarterDeckGranted();
    return null;
  }
  await decks.save(deck);
  await decks.saveActiveId(deck.id);
  await profiles.markStarterDeckGranted();
  return deck;
}
