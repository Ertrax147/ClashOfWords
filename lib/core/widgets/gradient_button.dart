import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import 'touch_hover.dart';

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
/// ve atenuado. Al pasar el mouse la sombra crece, y al enfocarlo con el
/// teclado aparece un anillo blanco (200 ms).
class GradientButton extends StatefulWidget {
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
  State<GradientButton> createState() => _GradientButtonState();
}

class _GradientButtonState extends State<GradientButton> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final enabled = widget.onPressed != null;
    final lifted = enabled && _hovered;
    final duration = AppMotion.of(context, AppMotion.quick);
    final button = Opacity(
      opacity: enabled ? 1 : 0.5,
      child: AnimatedContainer(
        duration: duration,
        curve: AppMotion.curve,
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: style.colors),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: style.shadow.withValues(alpha: lifted ? 0.65 : 0.45),
                    blurRadius: lifted ? 20 : 14,
                    offset: Offset(0, lifted ? 7 : 5),
                  ),
                ]
              : null,
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
            color: _focused ? AppColors.textPrimary : Colors.transparent,
            width: 3,
          ),
        ),
        // Con el dedo se levanta mientras se toca, como con el mouse.
        child: TouchHover(
          onActive: (value) => setState(() => _hovered = value),
          child: FilledButton(
            onPressed: widget.onPressed,
            onHover: (value) => setState(() => _hovered = value),
            onFocusChange: (value) => setState(() => _focused = value),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.transparent,
              disabledBackgroundColor: Colors.transparent,
              foregroundColor: style.foreground,
              disabledForegroundColor: style.foreground,
              shadowColor: Colors.transparent,
              minimumSize: Size(widget.expand ? double.infinity : 120, 56),
              tapTargetSize: MaterialTapTargetSize.padded,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              shape: const StadiumBorder(),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: minTouchTarget),
      child: button,
    );
  }
}
