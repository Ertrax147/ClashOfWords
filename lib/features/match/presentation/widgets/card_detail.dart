import 'package:flutter/material.dart';
import 'package:game_engine/game_engine.dart';

import '../../../../core/theme/rarity_colors.dart';
import '../../../../core/widgets/card_inspector.dart';
import '../../../catalog/domain/card_catalog.dart';

/// Muestra la carta [card] agrandada al centro, con el fondo borroso y el
/// brillo de su Rarity; un toque la da vuelta para ver el dorso (RF-05).
///
/// Es el mismo visor que usa el panel del profesor.
void showCardDetail(BuildContext context, GameCard card, CardCatalog catalog) {
  showCardViewer(
    context,
    asset: catalog.imageOf(card),
    accent: accentOfCard(card),
    speakText: card.name,
    shiny: switch (card) {
      Creature(:final rarity) => rarity.index >= Rarity.epic.index,
      Item(:final rarity) => rarity.index >= Rarity.epic.index,
      Effect(:final rarity) => rarity.index >= Rarity.epic.index,
      InitialEffect() => true,
    },
  );
}
