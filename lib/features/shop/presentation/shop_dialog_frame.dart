import 'package:flutter/material.dart';

import '../../../core/layout/screen_size.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_motion.dart';

/// Fondo morado oscuro de las ventanas de la tienda.
const shopPanelColor = AppColors.panel;

/// Borde morado de las ventanas de la tienda.
const shopBorderColor = AppColors.panelBorder;

/// Marco común de las ventanas modales de la tienda: fondo morado oscuro,
/// borde morado, un [icon] a la izquierda del [title] y una X para cerrar.
///
/// Nunca es más alta que la pantalla: el título queda fijo arriba y el
/// contenido hace scroll si no cabe (por ejemplo en un celular).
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
    final phone = context.isPhone;
    final padding = phone ? AppSpacing.md : AppSpacing.lg;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: context.dialogInsetPadding,
      child: ConstrainedBox(
        // Nunca más alta que la pantalla: el título queda fijo y el
        // contenido hace scroll si no cabe.
        constraints: BoxConstraints(
          maxWidth: maxWidth,
          maxHeight: context.maxDialogHeight,
        ),
        child: Material(
          color: shopPanelColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
            side: const BorderSide(color: shopBorderColor, width: 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  padding,
                  phone ? AppSpacing.xs : padding,
                  padding,
                  0,
                ),
                child: Row(
                  children: [
                    Icon(icon, color: iconColor),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        title,
                        overflow: TextOverflow.ellipsis,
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
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: padding),
                child: const Divider(color: shopBorderColor),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    padding,
                    AppSpacing.sm,
                    padding,
                    padding,
                  ),
                  // Si el contenido cambia de alto (un aviso, la apertura de
                  // un sobre), la ventana crece o se encoge en vez de saltar.
                  child: AnimatedSize(
                    duration: AppMotion.of(context, AppMotion.standard),
                    curve: AppMotion.curve,
                    alignment: Alignment.topCenter,
                    child: child,
                  ),
                ),
              ),
            ],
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
