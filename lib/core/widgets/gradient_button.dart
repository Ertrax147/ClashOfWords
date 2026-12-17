import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'chunky_button.dart';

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
  @override
  Widget build(BuildContext context) {
    // Todos los botones del juego comparten el estilo "3D chunky".
    return ChunkyButton(
      onPressed: widget.onPressed,
      secondary: widget.style == GradientButtonStyle.secondary,
      expand: widget.expand,
      child: widget.child,
    );
  }
}
