import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Variante de color de un [GradientButton].
enum GradientButtonStyle {
  /// Amarillo a naranjo, con texto oscuro y sombra naranja.
  primary(
    colors: [AppColors.primaryStart, AppColors.primaryEnd],
    foreground: AppColors.onPrimary,
    shadow: AppColors.primaryEnd,
  ),

  /// Morado a magenta, con texto blanco.
  secondary(
    colors: [AppColors.accent, AppColors.magenta],
    foreground: AppColors.textPrimary,
    shadow: AppColors.accent,
  );

  const GradientButtonStyle({
    required this.colors,
    required this.foreground,
    required this.shadow,
  });

  final List<Color> colors;
  final Color foreground;
  final Color shadow;
}

/// Botón grande con degradado (RNF-10: al menos 48 dp de alto).
///
/// Por dentro es un [FilledButton] transparente sobre el degradado, así que
/// conserva su accesibilidad y su comportamiento. Con [onPressed] nulo se
/// ve atenuado.
class GradientButton extends StatelessWidget {
  /// Crea el botón.
  const GradientButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.style = GradientButtonStyle.primary,
    this.expand = true,
  });

  /// Acción al tocarlo, o `null` si está deshabilitado.
  final VoidCallback? onPressed;

  /// Texto (y quizá ícono) del botón.
  final Widget child;

  /// Colores del botón.
  final GradientButtonStyle style;

  /// Si ocupa todo el ancho disponible.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final button = Opacity(
      opacity: enabled ? 1 : 0.5,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: style.colors),
          borderRadius: BorderRadius.circular(28),
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: style.shadow.withValues(alpha: 0.45),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ]
              : null,
        ),
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            foregroundColor: style.foreground,
            disabledForegroundColor: style.foreground,
            shadowColor: Colors.transparent,
            minimumSize: Size(expand ? double.infinity : 120, 56),
            tapTargetSize: MaterialTapTargetSize.padded,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            shape: const StadiumBorder(),
          ),
          child: child,
        ),
      ),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: minTouchTarget),
      child: button,
    );
  }
}
