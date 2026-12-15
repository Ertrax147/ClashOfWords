import 'package:game_engine/game_engine.dart';

// Funciones de apoyo para los tests de los rivales del sistema.

/// Todas las cartas de [player] que hay en la partida, estén donde estén.
///
/// Sirve para comprobar que un rival no pierde ni duplica cartas: el Initial
/// Effect va aparte y no se mueve, así que la cantidad debe ser siempre la del
/// Deck.
List<MatchCard> allCardsOf(GameMatch match, Player player) {
  final cards = <MatchCard>[];
  for (final area in Player.values.map(match.area)) {
    final inPlay = area.creatureInPlay;
    cards.addAll([
      ...area.deck,
      ...area.hand,
      ...area.discardStack,
      ...area.trophyStack,
      ...area.tiedCards,
      for (final effect in area.effectsInPlay) effect.effect,
      if (inPlay != null) ...[inPlay.creature, ...inPlay.items],
    ]);
  }
  return cards.where((card) => card.owner == player).toList();
}

/// Decide el Commitment del perdedor del Clash pendiente con su rival, si la
/// partida lo está esperando.
void decideCommitment(GameMatch match, Map<Player, SystemOpponent> opponents) {
  final loser = match.awaitingCommitment;
  if (loser == null) return;
  final choice = opponents[loser]!.commitmentChoice(match);
  if (choice == null) {
    match.declineCommitment();
  } else {
    match.useInitialEffect(loser, choice);
  }
}
