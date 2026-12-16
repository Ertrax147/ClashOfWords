import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_motion.dart';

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
      insetPadding: const EdgeInsets.all(AppSpacing.lg),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Material(
          color: shopPanelColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
            side: const BorderSide(color: shopBorderColor, width: 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(icon, color: iconColor),
                    const SizedBox(width: AppSpacing.sm),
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
                const SizedBox(height: AppSpacing.sm),
                // Si el contenido cambia de alto (un aviso, la apertura de
                // un sobre), la ventana crece o se encoge en vez de saltar.
                AnimatedSize(
                  duration: AppMotion.of(context, AppMotion.standard),
                  curve: AppMotion.curve,
                  alignment: Alignment.topCenter,
                  child: child,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Abre una ventana modal con la entrada común de la app: se funde y crece
/// un poco (300 ms), y sale más rápido (150 ms).
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) => showDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  builder: builder,
  animationStyle: const AnimationStyle(
    duration: AppMotion.enter,
    curve: AppMotion.enterCurve,
    reverseDuration: AppMotion.exit,
    reverseCurve: AppMotion.exitCurve,
  ),
);
