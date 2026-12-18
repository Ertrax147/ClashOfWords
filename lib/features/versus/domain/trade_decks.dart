import '../../collection/domain/collection.dart';
import '../../deck_builder/domain/saved_deck.dart';

/// Mazos que pierden la carta [cardId] porque el estudiante la entregó en un
/// intercambio y ya no tiene copias suficientes en su [collection] (RF-13,
/// CU-07 5a).
///
/// Devuelve cada mazo afectado de [decks] ya corregido: con tantas copias de
/// [cardId] como quedan en la colección, o sin Initial Effect si era ese. Los
/// mazos que no la usan no se devuelven.
List<SavedDeck> decksLosingCard(
  String cardId,
  List<SavedDeck> decks,
  Collection collection,
) {
  final owned = collection.copiesOf(cardId);
  return [
    for (final deck in decks)
      if (deck.copiesOf(cardId) > owned)
        deck.withCopies(cardId, owned)
      else if (deck.initialEffectId == cardId && owned <= 0)
        deck.copyWith(clearInitialEffect: true),
  ];
}
