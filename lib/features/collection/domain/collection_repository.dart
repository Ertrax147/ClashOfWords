import '../../deck_builder/domain/saved_deck.dart';
import 'collection.dart';

/// Dónde se guardan las cartas que tiene el estudiante con la sesión activa
/// (CU-10).
abstract interface class CollectionRepository {
  /// La colección del estudiante.
  Future<Collection> load();

  /// Arma el mazo inicial del motor, lo agrega a la colección con
  /// [CardOrigin.starterDeck] y lo devuelve para guardarlo como mazo activo
  /// (RF-11). Se puede llamar más de una vez: quien decide si ya se entregó
  /// es quien llama. Lanza [StarterDeckAlreadyGranted] si el servidor dice
  /// que el estudiante ya lo recibió.
  Future<SavedDeck> grantStarterDeck();

  /// Agrega una copia de cada id en [cardIds] a la colección, con el
  /// [origin] indicado.
  Future<void> addCards(List<String> cardIds, CardOrigin origin);
}

/// El servidor ya le había entregado el mazo inicial a este estudiante
/// (`ya_entregado` de API-11), por ejemplo antes de reinstalar la app.
class StarterDeckAlreadyGranted implements Exception {
  /// Crea el aviso.
  const StarterDeckAlreadyGranted();

  @override
  String toString() => 'StarterDeckAlreadyGranted';
}
