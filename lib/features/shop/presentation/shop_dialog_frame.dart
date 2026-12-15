import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Fondo morado oscuro de las ventanas de la tienda.
const shopPanelColor = AppColors.panel;

/// Borde morado de las ventanas de la tienda.
const shopBorderColor = AppColors.panelBorder;

/// Marco común de las ventanas modales de la tienda: fondo morado oscuro,
/// borde morado, un [icon] a la izquierda del [title] y una X para cerrar.
class ShopDialogFrame extends StatelessWidget {
  /// Crea el marco con su contenido.
  const ShopDialogFrame({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.child,
    this.maxWidth = 560,
  });

  /// Ícono a la izquierda del título.
  final IconData icon;

  /// Color del [icon].
  final Color iconColor;

  /// Título de la ventana.
  final String title;

  /// Contenido bajo el título.
  final Widget child;

  /// Ancho máximo de la ventana.
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Material(
          color: shopPanelColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: shopBorderColor, width: 2),
          ),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(icon, color: iconColor),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const Divider(color: shopBorderColor),
                const SizedBox(height: 8),
                child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
