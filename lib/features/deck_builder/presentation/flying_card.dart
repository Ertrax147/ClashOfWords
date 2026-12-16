import 'package:flutter/material.dart';
import 'package:game_engine/game_engine.dart';

import '../../../core/theme/app_motion.dart';
import '../../catalog/domain/card_catalog.dart';
import '../../match/presentation/widgets/card_view.dart';

/// Copia de una carta que viaja de la grilla al panel del mazo cuando se
/// agrega (350 ms). Se pone en el `Overlay`, no atrapa toques y se quita sola
/// al llegar.
class FlyingCard extends StatelessWidget {
  /// Crea el viaje de [card] desde el rectángulo [from] hasta el punto [to].
  const FlyingCard({
    super.key,
    required this.card,
    required this.catalog,
    required this.from,
    required this.to,
    required this.onDone,
  });

  /// Carta que viaja.
  final GameCard card;

  /// Catálogo con las imágenes.
  final CardCatalog catalog;

  /// Dónde estaba la carta en la grilla, en coordenadas de pantalla.
  final Rect from;

  /// Hacia dónde va, en coordenadas de pantalla.
  final Offset to;

  /// Se llama al llegar, para quitar la capa.
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 350),
        curve: AppMotion.curve,
        onEnd: onDone,
        builder: (context, t, _) {
          final center = Offset.lerp(from.center, to, t)!;
          // Se achica mientras viaja y se desvanece al final.
          final scale = 1 - 0.65 * t;
          final opacity = (1 - t * t * t).clamp(0.0, 1.0);
          return Stack(
            children: [
              Positioned(
                left: center.dx - from.width / 2,
                top: center.dy - from.height / 2,
                width: from.width,
                height: from.height,
                child: Opacity(
                  opacity: opacity,
                  child: Transform.scale(
                    scale: scale,
                    child: CardView(
                      card: card,
                      catalog: catalog,
                      height: from.height,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
