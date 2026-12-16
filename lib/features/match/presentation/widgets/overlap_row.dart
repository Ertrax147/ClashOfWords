import 'package:flutter/material.dart';

/// Fila de [children] del mismo ancho, [itemWidth], dentro de [width].
///
/// Si caben una al lado de la otra, se separan [gap]; si no, se solapan lo
/// justo para que la última termine en el borde, en vez de cortarse o
/// necesitar scroll. Cada hijo queda sobre el anterior.
class OverlapRow extends StatelessWidget {
  /// Crea la fila.
  const OverlapRow({
    super.key,
    required this.width,
    required this.itemWidth,
    required this.height,
    required this.children,
    this.gap = 8,
  });

  /// Ancho disponible para toda la fila.
  final double width;

  /// Ancho de cada hijo.
  final double itemWidth;

  /// Alto de cada hijo.
  final double height;

  /// Separación entre hijos cuando no hace falta solapar.
  final double gap;

  /// Los elementos, en orden.
  final List<Widget> children;

  /// Distancia entre el borde izquierdo de un hijo y el del siguiente.
  double get step {
    final count = children.length;
    if (count <= 1) return itemWidth + gap;
    final roomy = itemWidth + (count - 1) * (itemWidth + gap);
    return roomy <= width ? itemWidth + gap : (width - itemWidth) / (count - 1);
  }

  @override
  Widget build(BuildContext context) {
    final step = this.step;
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = 0; i < children.length; i++)
            Positioned(left: i * step, top: 0, child: children[i]),
        ],
      ),
    );
  }
}
