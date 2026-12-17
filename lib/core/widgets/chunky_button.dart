import 'package:flutter/material.dart';

import '../theme/app_motion.dart';

/// Naranjo del botón principal.
const chunkyPrimary = Color(0xFFF97316);

/// Violeta del botón secundario.
const chunkySecondary = Color(0xFF7C3AED);

/// Negro del borde y de la sombra sólida.
const chunkyInk = Color(0xFF0B0B0B);

/// Botón "3D chunky" de todo el juego: relleno naranjo (principal) o violeta
/// (secundario), texto blanco Fredoka 600 de 17 px, borde negro de 3 px,
/// esquinas de 14 px, al menos 48 px de alto y una sombra sólida de 6 px hacia
/// abajo, sin difuminar.
///
/// Al pasar el mouse sube 2 px y la sombra crece a 8 px; al apretarlo baja
/// 5 px y la sombra se achica a 1 px, como si se hundiera. Con [onPressed]
/// nulo se ve atenuado y quieto. Conserva el foco de teclado (anillo blanco)
/// y la semántica de botón.
class ChunkyButton extends StatefulWidget {
  /// Crea el botón con [child] (normalmente un texto) y un [icon] opcional.
  const ChunkyButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.icon,
    this.secondary = false,
    this.expand = false,
  });

  /// Acción al tocarlo, o `null` si está deshabilitado.
  final VoidCallback? onPressed;

  /// Contenido, normalmente un [Text].
  final Widget child;

  /// Ícono antes del contenido.
  final IconData? icon;

  /// Si es el violeta secundario en vez del naranjo principal.
  final bool secondary;

  /// Si ocupa todo el ancho disponible.
  final bool expand;

  @override
  State<ChunkyButton> createState() => _ChunkyButtonState();
}

class _ChunkyButtonState extends State<ChunkyButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final lifted = enabled && _hovered && !_pressed;
    final pressed = enabled && _pressed;
    // La cara sube o baja y la sombra se ajusta para que su borde de abajo
    // quede fijo, como en un botón físico.
    final dy = pressed ? 5.0 : (lifted ? -2.0 : 0.0);
    final shadow = !enabled ? 6.0 : (pressed ? 1.0 : (lifted ? 8.0 : 6.0));
    final duration = AppMotion.of(context, const Duration(milliseconds: 90));
    final radius = BorderRadius.circular(14);
    final fill = widget.secondary ? chunkySecondary : chunkyPrimary;

    final label = DefaultTextStyle.merge(
      style: const TextStyle(
        fontFamily: 'Fredoka',
        fontWeight: FontWeight.w600,
        fontSize: 17,
        color: Colors.white,
        height: 1.1,
      ),
      child: IconTheme.merge(
        data: const IconThemeData(color: Colors.white, size: 22),
        child: Row(
          mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (widget.icon != null) ...[
              Icon(widget.icon),
              const SizedBox(width: 8),
            ],
            Flexible(child: widget.child),
          ],
        ),
      ),
    );

    final face = AnimatedContainer(
      duration: duration,
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(0, dy, 0),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: radius,
        border: Border.all(
          color: _focused ? Colors.white : chunkyInk,
          width: 3,
        ),
        boxShadow: [BoxShadow(color: chunkyInk, offset: Offset(0, shadow))],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: widget.onPressed,
          onHover: (value) => setState(() => _hovered = value),
          onHighlightChanged: (value) => setState(() => _pressed = value),
          onFocusChange: (value) => setState(() => _focused = value),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 96),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
              child: Center(
                widthFactor: widget.expand ? null : 1,
                child: label,
              ),
            ),
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        // Espacio para la sombra y para lo que sube, así no empuja a nadie.
        child: Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 8),
          child: face,
        ),
      ),
    );
  }
}
