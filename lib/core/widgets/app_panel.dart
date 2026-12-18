import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'game_ui.dart';

/// Panel oscuro con borde y esquinas biseladas, base de tarjetas y ventanas.
///
/// Es un [Material] y no un `Container` con color, para que los `ListTile`
/// y los `InkWell` de adentro puedan pintar sus efectos.
class AppPanel extends StatelessWidget {
  /// Crea el panel con su [child].
  const AppPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.borderColor = AppColors.panelBorder,
  });

  /// Contenido.
  final Widget child;

  /// Margen interior.
  final EdgeInsetsGeometry padding;

  /// Acción al tocarlo, o `null` si no es un botón.
  final VoidCallback? onTap;

  /// Color del borde.
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    // Marco biselado, como los paneles del juego, con un degradado suave.
    final shape = bevelShape(cut: 12, line: borderColor, width: 1.5);
    final content = Padding(padding: padding, child: child);
    return Material(
      type: MaterialType.transparency,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: ShapeDecoration(
          shape: shape,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF26213D), AppColors.panel, Color(0xFF191528)],
          ),
        ),
        child: onTap == null ? content : InkWell(onTap: onTap, child: content),
      ),
    );
  }
}
