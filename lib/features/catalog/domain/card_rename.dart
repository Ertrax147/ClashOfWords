import 'package:game_engine/game_engine.dart';

/// Copia de [card] con otro [name]; el resto de la carta queda igual.
///
/// El nombre es lo único que el panel cambia de la carta del motor: sus
/// reglas (Rarity, Class, Power, habilidades) no se editan.
GameCard renamedCard(GameCard card, String name) => switch (card) {
  Creature() => Creature(
    id: card.id,
    name: name,
    rarity: card.rarity,
    cardClass: card.cardClass,
    power: card.power,
    duration: card.duration,
    abilities: card.abilities,
  ),
  Item() => Item(
    id: card.id,
    name: name,
    rarity: card.rarity,
    classes: card.classes,
    powerBonus: card.powerBonus,
    grantedRarity: card.grantedRarity,
    grantedDuration: card.grantedDuration,
    forbiddenRarities: card.forbiddenRarities,
  ),
  Effect() => Effect(
    id: card.id,
    name: name,
    rarity: card.rarity,
    duration: card.duration,
    abilities: card.abilities,
  ),
  InitialEffect() => InitialEffect(id: card.id, name: name, kind: card.kind),
};
