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
    // Sin reflejo holográfico en la partida: tapaba el texto de la carta.
    shiny: false,
  );
}
