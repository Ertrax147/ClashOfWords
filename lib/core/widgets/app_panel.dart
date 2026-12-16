import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';

/// Panel oscuro con borde y esquinas de 16, base de tarjetas y ventanas.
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
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.card),
      side: BorderSide(color: borderColor, width: 1.5),
    );
    return Material(
      color: AppColors.panel,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : InkWell(
              onTap: onTap,
              child: Padding(padding: padding, child: child),
            ),
    );
  }
}
