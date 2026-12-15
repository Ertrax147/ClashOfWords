import 'package:flutter/material.dart';
import 'package:game_engine/game_engine.dart';

import '../../../catalog/domain/card_catalog.dart';
import 'card_detail.dart';

/// Proporción ancho/alto de las cartas impresas.
const cardAspectRatio = 1000 / 1415;

/// Imagen de una carta del catálogo.
///
/// Un toque llama a [onTap]; una pulsación larga la muestra en grande, para
/// leer bien su texto (vista ampliada, RF-05).
class CardView extends StatelessWidget {
  /// Crea la carta [card] con la altura [height].
  const CardView({
    super.key,
    required this.card,
    required this.catalog,
    required this.height,
    this.onTap,
    this.dimmed = false,
    this.highlighted = false,
    this.borderColor,
  });

  /// Carta a mostrar.
  final GameCard card;

  /// Catálogo con las imágenes.
  final CardCatalog catalog;

  /// Altura de la carta; el ancho sale de la proporción de las cartas.
  final double height;

  /// Acción al tocarla, o `null` si no se puede tocar.
  final VoidCallback? onTap;

  /// Si se muestra atenuada, por ejemplo porque no se puede jugar ahora.
  final bool dimmed;

  /// Si se resalta con un borde, por ejemplo porque se puede jugar.
  final bool highlighted;

  /// Color del borde cuando no está resaltada, por ejemplo el del dueño de
  /// la carta. Sin él, la carta no lleva borde.
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final image = catalog.imageOf(card);
    return GestureDetector(
      onTap: onTap,
      onLongPress: () => showCardDetail(context, card, catalog),
      child: Opacity(
        opacity: dimmed ? 0.45 : 1,
        child: Container(
          height: height,
          width: height * cardAspectRatio,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(height * 0.04),
            border: highlighted
                ? Border.all(color: Colors.amberAccent, width: 3)
                : borderColor != null
                ? Border.all(color: borderColor!, width: 3)
                : null,
            boxShadow: const [BoxShadow(blurRadius: 4, color: Colors.black45)],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(height * 0.04),
            child: Image.asset(image, fit: BoxFit.cover),
          ),
        ),
      ),
    );
  }
}

/// Espacio vacío del tamaño de una carta, para cuando no hay ninguna.
///
/// Lleva un borde punteado y un ícono tenue, para que se note que es un
/// lugar de la mesa y qué va ahí.
class EmptyCardSlot extends StatelessWidget {
  /// Crea el espacio con la altura [height], un [label] y un [icon]
  /// opcionales.
  const EmptyCardSlot({
    super.key,
    required this.height,
    this.label,
    this.icon,
    this.color = Colors.white38,
  });

  /// Altura del espacio.
  final double height;

  /// Texto que se muestra dentro, por ejemplo "Creature".
  final String? label;

  /// Ícono tenue sobre el texto.
  final IconData? icon;

  /// Color del borde y del ícono. El texto va siempre claro, para que se
  /// lea sobre la madera (RNF-10).
  final Color color;

  @override
  Widget build(BuildContext context) {
    final radius = height * 0.04;
    return CustomPaint(
      painter: _DashedBorderPainter(color: color, radius: radius),
      child: SizedBox(
        height: height,
        width: height * cardAspectRatio,
        child: Padding(
          padding: const EdgeInsets.all(4),
          // En pantallas chicas el contenido se achica en vez de salirse.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null && height >= 90)
                  Icon(icon, color: color, size: height * 0.22),
                if (label != null)
                  Text(
                    label!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                      shadows: [Shadow(blurRadius: 3, color: Colors.black)],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Dibuja un borde punteado con esquinas redondeadas.
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  static const _dash = 8.0;
  static const _space = 5.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          Radius.circular(radius),
        ),
      );
    for (final metric in outline.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += _dash + _space) {
        canvas.drawPath(metric.extractPath(d, d + _dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
