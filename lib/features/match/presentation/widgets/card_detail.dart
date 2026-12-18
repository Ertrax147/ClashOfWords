import 'package:flutter/material.dart';
import 'package:game_engine/game_engine.dart';

import '../../../../core/theme/rarity_colors.dart';
import '../../../../core/widgets/card_inspector.dart';
import '../../../catalog/domain/card_catalog.dart';

/// Muestra la carta [card] agrandada al centro, con el fondo borroso y el
/// brillo de su Rarity; un toque la da vuelta para ver el dorso (RF-05).
///
/// Es el mismo visor que usa el panel del profesor.
///
/// Con [shiny], las cartas Epic y Legendary llevan un reflejo holográfico
/// leve sobre el arte. Por defecto va apagado: en la partida no lleva reflejo.
void showCardDetail(
  BuildContext context,
  GameCard card,
  CardCatalog catalog, {
  bool shiny = false,
}) {
  showCardViewer(
    context,
    asset: catalog.imageOf(card),
    accent: accentOfCard(card),
    speakText: card.name,
    shiny: shiny && isShinyCard(card),
  );
}

/// Si [card] es Epic o Legendary, las que llevan reflejo holográfico.
bool isShinyCard(GameCard card) => switch (card) {
  Creature(:final rarity) ||
  Item(:final rarity) ||
  Effect(:final rarity) => rarity == Rarity.epic || rarity == Rarity.legendary,
  InitialEffect() => false,
};
