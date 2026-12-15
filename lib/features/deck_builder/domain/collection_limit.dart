import 'package:game_engine/game_engine.dart';

import '../../collection/domain/collection.dart';
import 'saved_deck.dart';

/// Por qué no se puede agregar [card] al [deck] según las copias que hay en
/// la [collection] del estudiante, o `null` si se puede (RF-03, CU-05).
String? explainCollectionLimit(
  GameCard card,
  SavedDeck deck,
  Collection collection,
) {
  final owned = collection.copiesOf(card.id);
  if (owned <= 0) {
    return 'You do not have ${card.name} in your collection.';
  }
  // Un Initial Effect solo necesita tenerse: no hay copias que contar.
  if (card is InitialEffect) return null;
  if (deck.copiesOf(card.id) >= owned) {
    return 'You only have $owned cop${owned == 1 ? 'y' : 'ies'} of '
        '${card.name} in your collection.';
  }
  return null;
}
