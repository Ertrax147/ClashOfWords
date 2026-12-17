import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'game_ui.dart';

/// Fondo de las pantallas: degradado morado oscuro de arriba a abajo con un
/// brillo radial arriba, como en el Figma.
///
/// Se usa como `body` de un `Scaffold` con `backgroundColor` transparente.
///
/// El fondo llega hasta los bordes, pero el [child] queda dentro de la zona
/// segura: no se mete bajo la cámara, el notch ni las barras del sistema.
class AppBackground extends StatelessWidget {
  /// Crea el fondo con su [child].
  const AppBackground({super.key, required this.child, this.embers = false});

  /// Contenido de la pantalla.
  final Widget child;

  /// Si sobre el fondo suben brasas y se ve un patrón de rombos, como en los
  /// menús de un juego. Las brasas se detienen solas a los 90 segundos.
  final bool embers;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.backgroundTop, AppColors.backgroundBottom],
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -1.1),
            radius: 0.9,
            colors: [
              AppColors.accent.withValues(alpha: 0.28),
              AppColors.accent.withValues(alpha: 0),
            ],
          ),
        ),
        child: SizedBox.expand(
          child: embers
              ? EmberField(child: SafeArea(child: child))
              : SafeArea(child: child),
        ),
      ),
    );
  }
}
