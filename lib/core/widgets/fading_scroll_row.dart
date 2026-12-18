import 'package:flutter/widgets.dart';

/// Fila que se desplaza hacia el lado, con los bordes desvanecidos solo
/// donde queda contenido por ver: así se nota que hay más filtros a la
/// derecha (o a la izquierda) en vez de verse cortados.
///
/// Si todo cabe, se ve igual que una fila normal, sin desvanecido.
class FadingHorizontalScroll extends StatefulWidget {
  /// Crea la fila con su [child], normalmente un `Row`.
  const FadingHorizontalScroll({
    super.key,
    required this.child,
    this.fade = 32,
  });

  /// Contenido que se desplaza.
  final Widget child;

  /// Ancho del desvanecido en cada borde.
  final double fade;

  @override
  State<FadingHorizontalScroll> createState() => _FadingHorizontalScrollState();
}

class _FadingHorizontalScrollState extends State<FadingHorizontalScroll> {
  final _controller = ScrollController();
  bool _moreLeft = false;
  bool _moreRight = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _update());
  }

  @override
  void didUpdateWidget(FadingHorizontalScroll oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _update());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _update() {
    if (!mounted || !_controller.hasClients) return;
    final position = _controller.position;
    if (!position.hasContentDimensions) return;
    final left = position.pixels > position.minScrollExtent + 1;
    final right = position.pixels < position.maxScrollExtent - 1;
    if (left != _moreLeft || right != _moreRight) {
      setState(() {
        _moreLeft = left;
        _moreRight = right;
      });
    }
  }

  bool _onNotification(Notification notification) {
    _update();
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final scroll = NotificationListener<ScrollMetricsNotification>(
      onNotification: _onNotification,
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: _onNotification,
        child: SingleChildScrollView(
          controller: _controller,
          scrollDirection: Axis.horizontal,
          child: widget.child,
        ),
      ),
    );
    // La máscara va siempre (opaca si todo cabe): quitarla y ponerla
    // rearmaría el scroll y perdería su posición.
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) {
        final f = rect.width <= 0
            ? 0.0
            : (widget.fade / rect.width).clamp(0.0, 0.45);
        return LinearGradient(
          stops: [0, f, 1 - f, 1],
          colors: [
            _moreLeft ? const Color(0x00FFFFFF) : const Color(0xFFFFFFFF),
            const Color(0xFFFFFFFF),
            const Color(0xFFFFFFFF),
            _moreRight ? const Color(0x00FFFFFF) : const Color(0xFFFFFFFF),
          ],
        ).createShader(rect);
      },
      child: scroll,
    );
  }
}
