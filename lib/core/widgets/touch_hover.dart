import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';

/// Da a los efectos de hover un equivalente táctil: mientras un dedo (o un
/// lápiz) toca [child], avisa con [onActive] y sigue su posición con
/// [onMove], como el mouse al pasar por encima.
///
/// Lee los punteros directamente con un [Listener], sin entrar a la arena de
/// gestos: el toque para abrir, el arrastre de un diálogo y el scroll siguen
/// funcionando igual. Si la lista que contiene a [child] empieza a
/// desplazarse, el toque se suelta solo, para que la carta no se incline
/// mientras se hace scroll.
///
/// El mouse no pasa por aquí: lo siguen manejando los `MouseRegion`.
class TouchHover extends StatefulWidget {
  /// Crea el equivalente táctil sobre [child].
  const TouchHover({
    super.key,
    required this.child,
    this.onActive,
    this.onMove,
    this.enabled = true,
  });

  /// Elemento que se toca.
  final Widget child;

  /// `true` al apoyar el dedo y `false` al soltarlo, cancelarlo o al empezar
  /// el scroll.
  final ValueChanged<bool>? onActive;

  /// Posición del dedo, local a [child], al apoyarlo y al moverlo.
  final ValueChanged<Offset>? onMove;

  /// Si responde al toque.
  final bool enabled;

  @override
  State<TouchHover> createState() => _TouchHoverState();
}

class _TouchHoverState extends State<TouchHover> {
  /// Dedo que se sigue; los demás se ignoran.
  int? _pointer;

  ValueListenable<bool>? _scrolling;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scrolling = Scrollable.maybeOf(context)?.position.isScrollingNotifier;
    if (scrolling == _scrolling) return;
    _scrolling?.removeListener(_onScroll);
    _scrolling = scrolling?..addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrolling?.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    if (_scrolling?.value ?? false) _release();
  }

  void _release() {
    if (_pointer == null) return;
    _pointer = null;
    widget.onActive?.call(false);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (event) {
      if (!widget.enabled ||
          event.kind == PointerDeviceKind.mouse ||
          _pointer != null ||
          (_scrolling?.value ?? false)) {
        return;
      }
      _pointer = event.pointer;
      widget.onActive?.call(true);
      widget.onMove?.call(event.localPosition);
    },
    onPointerMove: (event) {
      if (event.pointer != _pointer) return;
      widget.onMove?.call(event.localPosition);
    },
    onPointerUp: (event) {
      if (event.pointer == _pointer) _release();
    },
    onPointerCancel: (event) {
      if (event.pointer == _pointer) _release();
    },
    child: widget.child,
  );
}
