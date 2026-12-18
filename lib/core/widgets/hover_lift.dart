import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_motion.dart';
import 'touch_hover.dart';

/// Envuelve una tarjeta para que suba un poco y brille al pasar el mouse, al
/// tocarla con el dedo o al enfocarla con el teclado (200 ms).
///
/// Si recibe [onActivate], el elemento entra al orden de tabulación y se
/// activa con Enter o Espacio; sin él, el [child] se encarga de su propio
/// foco (por ejemplo un `InkWell`).
class HoverLift extends StatefulWidget {
  /// Crea el efecto sobre [child].
  const HoverLift({
    super.key,
    required this.child,
    this.glowColor = AppColors.accent,
    this.radius = AppRadius.card,
    this.onActivate,
  });

  /// Elemento que sube.
  final Widget child;

  /// Color del brillo.
  final Color glowColor;

  /// Radio del brillo; el mismo que el del [child].
  final double radius;

  /// Acción de Enter o Espacio, o `null` si el [child] ya es enfocable.
  final VoidCallback? onActivate;

  @override
  State<HoverLift> createState() => _HoverLiftState();
}

class _HoverLiftState extends State<HoverLift> {
  bool _active = false;

  void _set(bool value) {
    if (_active != value) setState(() => _active = value);
  }

  @override
  Widget build(BuildContext context) {
    final duration = AppMotion.of(context, AppMotion.quick);
    final lifted = AnimatedSlide(
      duration: duration,
      curve: AppMotion.curve,
      offset: _active ? const Offset(0, -0.03) : Offset.zero,
      child: AnimatedContainer(
        duration: duration,
        curve: AppMotion.curve,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          boxShadow: [
            BoxShadow(
              color: widget.glowColor.withValues(alpha: _active ? 0.55 : 0),
              blurRadius: _active ? 24 : 0,
            ),
          ],
        ),
        child: widget.child,
      ),
    );
    final onActivate = widget.onActivate;
    if (onActivate != null) {
      return FocusableActionDetector(
        onShowHoverHighlight: _set,
        onShowFocusHighlight: _set,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              onActivate();
              return null;
            },
          ),
        },
        child: TouchHover(onActive: _set, child: lifted),
      );
    }
    return MouseRegion(
      onEnter: (_) => _set(true),
      onExit: (_) => _set(false),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: _set,
        child: TouchHover(onActive: _set, child: lifted),
      ),
    );
  }
}
