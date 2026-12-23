import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:game_engine/game_engine.dart';

import '../../../core/effects/card_3d.dart';
import '../../../core/effects/fx_canvas.dart';
import '../../catalog/domain/card_catalog.dart';
import '../../match/presentation/widgets/card_view.dart';
import '../../match/presentation/widgets/player_colors.dart';

/// Muestra el intercambio antes de su resultado (RF-13, CU-07): las dos
/// cartas giran una alrededor de la otra, cambian de dueño y la recibida
/// queda sellada con el color del estudiante. Después muestra [child].
///
/// Si solo hay una carta, se anima esa. Al tocar la pantalla se salta. Con
/// las animaciones desactivadas en el sistema, muestra [child] de inmediato.
class TradeReveal extends StatefulWidget {
  /// Crea la animación.
  const TradeReveal({
    super.key,
    required this.received,
    required this.given,
    required this.catalog,
    required this.child,
  });

  /// Lo que dura completa.
  static const duration = Duration(milliseconds: 4300);

  /// Carta que recibe el estudiante, o `null` si no recibe.
  final GameCard? received;

  /// Carta que entrega, o `null` si no entrega.
  final GameCard? given;

  /// Catálogo con las imágenes.
  final CardCatalog catalog;

  /// Resultado del intercambio, para después.
  final Widget child;

  @override
  State<TradeReveal> createState() => _TradeRevealState();
}

class _TradeRevealState extends State<TradeReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<Fleck> _flecks;
  bool _done = false;
  bool _felt = false;

  static final double _total = TradeReveal.duration.inMilliseconds / 1000;

  // Segundos en que empiezan a girar, dejan de girar, se separan y se sella.
  static const _spinFrom = 0.6;
  static const _spinTo = 2.25;
  static const _settled = 2.9;
  static const _sealed = 3.2;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: TradeReveal.duration,
    )..addListener(_feel);
    _done = widget.received == null && widget.given == null;
    _flecks = const Burst(
      44,
      [FleckShape.spark, FleckShape.disc],
      [humanColor, Colors.white, Color(0xFFFFD740)],
      speed: 2.8,
      gravity: 1,
      spread: 0.5,
    ).create(Random(5));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _done = true;
    } else if (!_done && _controller.status == AnimationStatus.dismissed) {
      _controller.forward().whenComplete(_finish);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _finish() {
    if (mounted && !_done) setState(() => _done = true);
  }

  void _feel() {
    if (_felt || _controller.value * _total < _sealed) return;
    _felt = true;
    HapticFeedback.mediumImpact();
  }

  static double _span(
    double t,
    double from,
    double to, [
    Curve curve = Curves.linear,
  ]) => curve.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    if (_done) return widget.child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _finish,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          return AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => _scene(size, _controller.value * _total),
          );
        },
      ),
    );
  }

  Widget _scene(Size size, double t) {
    final unit = min(size.height / 2.3, size.width / 2.05);
    final wide = size.width / unit;
    final center = size.center(Offset.zero);
    final spin = _span(t, _spinFrom, _spinTo);
    // Una vuelta y media: cada una termina en el lugar de la otra.
    final turn = 3 * pi * Curves.easeInOutCubic.transform(spin);
    final enter = _span(t, 0, _spinFrom, Curves.easeOutCubic);
    final leave = _span(t, _spinTo, _settled, Curves.easeInOutCubic);
    final swing = sin(spin * pi);
    final radius = min(0.82, wide * 0.27) * (1 - 0.35 * swing);
    final flip = 2 * pi * Curves.easeInOutCubic.transform(spin);
    final height = 1.3 * min(1.0, wide / 2.3);
    final changed = _span(spin, 0.35, 0.7);

    final cards = <(double, Widget)>[];
    void add(GameCard card, {required bool mine}) {
      final a = turn + (mine ? 0 : pi);
      final side = mine ? 1.0 : -1.0;
      var at = Offset(
        -cos(a) * radius,
        swing * 0.12 * side + (1 - enter) * 2.4 * side,
      );
      var depth = -sin(a) * radius * 1.1;
      var tall = height;
      var angle = (1 - enter) * 0.6 * side;
      if (mine) {
        // La entregada se va con el rival.
        at += Offset((wide * 0.75 + cos(a) * radius) * leave, -1.1 * leave);
        angle += 0.7 * leave;
        tall *= 1 - 0.45 * leave;
      } else {
        // La recibida queda al centro.
        at = Offset.lerp(at, Offset.zero, leave)!;
        depth *= 1 - leave;
        tall += (min(1.62, 1.62 * wide / 1.7) - height) * leave;
      }
      final owner = Color.lerp(
        mine ? humanColor : systemColor,
        mine ? systemColor : humanColor,
        changed,
      )!;
      final px = tall * unit;
      cards.add((
        depth,
        Positioned(
          left: center.dx + at.dx * unit - px * cardAspectRatio / 2,
          top: center.dy + at.dy * unit - px / 2,
          width: px * cardAspectRatio,
          height: px,
          child: DecoratedBox(
            decoration: BoxDecoration(
              boxShadow: [
                BoxShadow(
                  color: owner.withValues(
                    alpha: 0.55 * enter * (mine ? 1 - leave : 1),
                  ),
                  blurRadius: unit * 0.3,
                  spreadRadius: unit * 0.03,
                ),
              ],
            ),
            child: Card3D(
              width: px * cardAspectRatio,
              height: px,
              tiltY: flip + (mine ? 2 * leave : 0),
              angle: angle,
              depth: depth * unit,
              edgeColor: Color.lerp(owner, Colors.white, 0.25)!,
              child: CardView(card: card, catalog: widget.catalog, height: px),
            ),
          ),
        ),
      ));
    }

    if (widget.given case final card?) add(card, mine: true);
    if (widget.received case final card?) add(card, mine: false);
    cards.sort((a, b) => a.$1.compareTo(b.$1));

    return ClipRect(
      child: Opacity(
        opacity: 1 - _span(t, _total - 0.35, _total),
        child: Stack(
          clipBehavior: Clip.none,
          fit: StackFit.expand,
          children: [
            CustomPaint(
              painter: _TradeLightPainter(
                seconds: t,
                center: center,
                unit: unit,
                swing: swing,
              ),
            ),
            for (final (_, card) in cards) card,
            if (widget.received != null)
              IgnorePointer(
                child: CustomPaint(
                  painter: _SealPainter(
                    seconds: t,
                    from: _settled,
                    sealed: _sealed,
                    center: center,
                    unit: unit,
                    flecks: _flecks,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Luz y rayos detrás de las cartas, más fuertes a mitad del giro.
class _TradeLightPainter extends CustomPainter {
  const _TradeLightPainter({
    required this.seconds,
    required this.center,
    required this.unit,
    required this.swing,
  });

  final double seconds;
  final Offset center;
  final double unit;
  final double swing;

  static const _light = Color(0xFF59E6FF);

  @override
  void paint(Canvas canvas, Size size) {
    paintHalo(canvas, center, unit * 1.7, _light, 0.16 + 0.36 * swing);
    paintRays(
      canvas,
      center,
      unit * 1.8,
      _light,
      0.28 * swing,
      count: 18,
      turn: seconds * 1.5,
    );
  }

  @override
  bool shouldRepaint(_TradeLightPainter old) => old.seconds != seconds;
}

/// El aro que se cierra sobre la carta recibida.
class _SealPainter extends CustomPainter {
  const _SealPainter({
    required this.seconds,
    required this.from,
    required this.sealed,
    required this.center,
    required this.unit,
    required this.flecks,
  });

  final double seconds;
  final double from;
  final double sealed;
  final Offset center;
  final double unit;
  final List<Fleck> flecks;

  @override
  void paint(Canvas canvas, Size size) {
    if (seconds < from) return;
    final p = ((seconds - from) / (sealed - from)).clamp(0.0, 1.0);
    final since = seconds - sealed;
    final closed = Curves.easeInCubic.transform(p);
    paintRing(
      canvas,
      center,
      unit * (1.8 - 0.82 * closed),
      unit * 0.05,
      humanColor,
      since < 0 ? p : 1 - since / 0.7,
    );
    paintFlecks(canvas, flecks, since, center, unit);
  }

  @override
  bool shouldRepaint(_SealPainter old) => old.seconds != seconds;
}
