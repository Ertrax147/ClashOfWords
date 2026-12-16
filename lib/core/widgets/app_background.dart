import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Fondo de las pantallas: degradado morado oscuro de arriba a abajo con un
/// brillo radial arriba, como en el Figma.
///
/// Se usa como `body` de un `Scaffold` con `backgroundColor` transparente.
class AppBackground extends StatelessWidget {
  /// Crea el fondo con su [child].
  const AppBackground({super.key, required this.child});

  /// Contenido de la pantalla.
  final Widget child;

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
        child: SizedBox.expand(child: child),
      ),
    );
  }
}
