import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Reverso impreso de las cartas ("Clash of Words").
const cardBackAsset = 'assets/cards/card-back.jpg';

/// Proporción ancho/alto de las cartas impresas (la misma de `CardView`).
const _cardRatio = 1000 / 1415;

/// Reverso de una carta, con esquinas redondeadas y una sombra suave para
/// que se vea como un objeto. Mantiene la proporción de las cartas: el ancho
/// sale de la [height].
class CardBackImage extends StatelessWidget {
  /// Crea el reverso con la altura [height].
  const CardBackImage({super.key, required this.height, this.shadow = true});

  /// Altura del reverso.
  final double height;

  /// Si lleva sombra. Se apaga cuando varias cartas apiladas comparten la
  /// suya.
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(height * 0.06);
    return ExcludeSemantics(
      child: Container(
        height: height,
        width: height * _cardRatio,
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: shadow
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: height * 0.12,
                    offset: Offset(0, height * 0.04),
                  ),
                ]
              : null,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Image.asset(cardBackAsset, fit: BoxFit.cover),
        ),
      ),
    );
  }
}

/// Mazo o sobre hecho de reversos de carta abanicados, con una sombra
/// común. Con [cards] en 1 es un solo reverso.
class CardBackStack extends StatelessWidget {
  /// Crea el montón con [cards] reversos de altura [height].
  const CardBackStack({super.key, required this.height, this.cards = 3})
    : assert(cards >= 1);

  /// Altura de cada reverso.
  final double height;

  /// Cuántos reversos se ven.
  final int cards;

  @override
  Widget build(BuildContext context) {
    if (cards == 1) return CardBackImage(height: height);
    // Las cartas de abajo se giran un poco y se corren a la izquierda; la
    // de arriba queda recta, pegada a la derecha de la caja. La caja es lo
    // bastante ancha para contener el abanico sin desbordar.
    const spread = 0.09; // radianes entre la primera y la última
    final width = height * _cardRatio;
    final step = math.min(width * 0.12, 10.0);
    final boxWidth = width + (cards - 1) * step + height * 0.08;
    return SizedBox(
      width: boxWidth,
      height: height * 1.04,
      child: Stack(
        alignment: Alignment.centerRight,
        children: [
          for (var i = 0; i < cards; i++)
            Transform.rotate(
              angle: -(cards - 1 - i) / (cards - 1) * spread,
              alignment: Alignment.bottomCenter,
              child: Transform.translate(
                offset: Offset(-(cards - 1 - i) * step, 0),
                child: CardBackImage(height: height),
              ),
            ),
        ],
      ),
    );
  }
}
