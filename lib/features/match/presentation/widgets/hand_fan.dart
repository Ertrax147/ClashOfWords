import 'dart:math';

import 'package:flutter/material.dart';
import 'package:game_engine/game_engine.dart';

import '../../../catalog/domain/card_catalog.dart';
import '../../../../core/widgets/touch_hover.dart';
import 'card_view.dart';

/// Hand en abanico: las cartas un poco superpuestas y giradas desde el
/// centro, como se toman en la mano.
///
/// Con [hoverLift], la carta bajo el mouse sube, se agranda un poco y pasa
/// adelante, para leerla sin tapar las demás. Un toque llama a [onTap] si
/// se indica, y una pulsación larga la muestra en grande, como cualquier
/// [CardView]. La superposición nunca deja menos de [minVisible] píxeles
/// de cada carta a la vista, para que se pueda tocar (RNF-10): si no caben,
/// las cartas se achican hasta [minCardHeight].
class HandFan extends StatefulWidget {
  /// Crea el abanico con las [cards] de una Hand.
  const HandFan({
    super.key,
    required this.cards,
    required this.catalog,
    required this.cardHeight,
    this.minCardHeight = 0,
    this.onTap,
    this.isHighlighted,
    this.isDimmed,
    this.hoverLift = false,
  });

  /// Espacio mínimo a la vista de cada carta, el de un botón (48 dp).
  static const minVisible = 48.0;

  /// Cuánto se ve del alto de la carta al subir, relativo a su altura.
  static const liftFactor = 0.16;

  /// Cartas de la Hand, de izquierda a derecha.
  final List<MatchCard> cards;

  /// Catálogo con las imágenes.
  final CardCatalog catalog;

  /// Altura deseada de cada carta.
  final double cardHeight;

  /// Altura mínima a la que se achican las cartas si no caben.
  final double minCardHeight;

  /// Acción al tocar una carta, o `null` si no se pueden tocar.
  final void Function(MatchCard card)? onTap;

  /// Si una carta se resalta, por ejemplo porque se puede jugar.
  final bool Function(MatchCard card)? isHighlighted;

  /// Si una carta se atenúa, por ejemplo porque no se puede jugar ahora.
  final bool Function(MatchCard card)? isDimmed;

  /// Si la carta bajo el mouse sube.
  final bool hoverLift;

  /// Alto total que ocupa un abanico con cartas de altura [cardHeight],
  /// contando lo que suben y el arco.
  static double heightFor(double cardHeight) => cardHeight * 1.24;

  @override
  State<HandFan> createState() => _HandFanState();
}

class _HandFanState extends State<HandFan> {
  /// Id de la carta bajo el mouse.
  int? _hovered;

  static const _hoverTime = Duration(milliseconds: 140);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cards = widget.cards;
        final count = cards.length;
        // Se deja un margen a cada lado para lo que asoman las cartas
        // giradas de los extremos.
        final margin = count < 2 ? 0.0 : widget.cardHeight * 0.08;
        final width = constraints.maxWidth - 2 * margin;
        // Si las cartas no caben dejando ver [minVisible] de cada una, se
        // achican.
        final fitWidth = count < 2
            ? width
            : width - HandFan.minVisible * (count - 1);
        final height = min(
          widget.cardHeight,
          max(widget.minCardHeight, fitWidth / cardAspectRatio),
        );
        final cardWidth = height * cardAspectRatio;
        final step = count < 2
            ? 0.0
            : min(cardWidth * 0.62, (width - cardWidth) / (count - 1));
        final total = cardWidth + step * (count - 1);
        final left0 = margin + max(0.0, (width - total) / 2);
        final lift = height * HandFan.liftFactor;
        final mid = (count - 1) / 2;
        // Los extremos del abanico se giran y bajan un poco.
        final spread = count < 2 ? 0.0 : min(0.07, 0.3 / count);

        Widget card(int i) {
          final matchCard = cards[i];
          final hovered = widget.hoverLift && _hovered == matchCard.id;
          final offset = i - mid;
          return AnimatedPositioned(
            key: ValueKey(matchCard.id),
            duration: _hoverTime,
            curve: Curves.easeOut,
            left: left0 + step * i,
            top: hovered
                ? 0
                : lift + min(offset * offset * 0.012, 0.06) * height,
            child: MouseRegion(
              onEnter: widget.hoverLift
                  ? (_) => setState(() => _hovered = matchCard.id)
                  : null,
              onExit: widget.hoverLift
                  ? (_) => setState(() {
                      if (_hovered == matchCard.id) _hovered = null;
                    })
                  : null,
              // Con el dedo, la carta sube mientras se toca.
              child: TouchHover(
                enabled: widget.hoverLift,
                onActive: (down) => setState(() {
                  if (down) {
                    _hovered = matchCard.id;
                  } else if (_hovered == matchCard.id) {
                    _hovered = null;
                  }
                }),
                child: AnimatedRotation(
                  duration: _hoverTime,
                  turns: hovered ? 0 : offset * spread / (2 * pi),
                  alignment: Alignment.bottomCenter,
                  child: AnimatedScale(
                    duration: _hoverTime,
                    scale: hovered ? 1.06 : 1,
                    alignment: Alignment.bottomCenter,
                    child: CardView(
                      card: matchCard.card,
                      catalog: widget.catalog,
                      height: height,
                      highlighted:
                          widget.isHighlighted?.call(matchCard) ?? false,
                      dimmed: widget.isDimmed?.call(matchCard) ?? false,
                      onTap: widget.onTap == null
                          ? null
                          : () => widget.onTap!(matchCard),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        // La carta bajo el mouse se dibuja al final, para que quede encima.
        final order = [
          for (var i = 0; i < count; i++)
            if (!(widget.hoverLift && cards[i].id == _hovered)) i,
          for (var i = 0; i < count; i++)
            if (widget.hoverLift && cards[i].id == _hovered) i,
        ];
        return SizedBox(
          width: constraints.maxWidth,
          height: HandFan.heightFor(height),
          child: Stack(
            clipBehavior: Clip.none,
            children: [for (final i in order) card(i)],
          ),
        );
      },
    );
  }
}
