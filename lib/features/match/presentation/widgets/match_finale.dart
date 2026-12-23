import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:game_engine/game_engine.dart';

import '../../../../core/effects/card_3d.dart';
import '../../../../core/effects/fx_canvas.dart';
import '../../../catalog/domain/card_catalog.dart';
import 'card_view.dart';
import 'player_colors.dart';
import 'trophy_3d.dart';

/// Cómo terminó la partida para el estudiante de esta tablet.
enum MatchOutcome {
  /// Ganó.
  win,

  /// Perdió.
  lose,

  /// Empató.
  draw,
}

/// Celebración del final de la partida, sobre la mesa (CU-01).
///
/// Al ganar o empatar, las cartas giran y se juntan en un trofeo (dos si es
/// empate). Al perder, se ordenan solas y de ellas nace un brote, para
/// invitar a jugar de nuevo. Se va sola o al tocarla, y deja ver la mesa.
/// Con las animaciones desactivadas en el sistema no se muestra.
class MatchFinale extends StatefulWidget {
  /// Crea la celebración.
  const MatchFinale({
    super.key,
    required this.outcome,
    required this.cards,
    required this.catalog,
  });

  /// Lo que dura completa.
  static const duration = Duration(milliseconds: 5200);

  /// Cómo terminó la partida.
  final MatchOutcome outcome;

  /// Cartas que participan. Se usan las últimas, hasta [maxCards].
  final List<GameCard> cards;

  /// Máximo de cartas que se animan.
  static const maxCards = 7;

  /// Catálogo con las imágenes.
  final CardCatalog catalog;

  @override
  State<MatchFinale> createState() => _MatchFinaleState();
}

class _MatchFinaleState extends State<MatchFinale>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<GameCard> _cards;
  late final List<Fleck> _flecks;
  bool _done = false;
  bool _felt = false;

  /// Momento en que aparece el trofeo o nace el brote.
  static const _reveal = 1.45;

  /// Lo que tarda en desvanecerse al final.
  static const _fade = 0.5;

  bool get _lost => widget.outcome == MatchOutcome.lose;

  static final _noise = List<double>.generate(60, (i) {
    final x = sin(i * 127.1 + 3.7) * 43758.5;
    return (x - x.floorToDouble()) * 2 - 1;
  });

  /// Valor fijo entre -1 y 1, distinto para cada [i].
  static double _vary(int i) => _noise[(i * 7) % _noise.length];

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: MatchFinale.duration,
    )..addListener(_feel);
    final all = widget.cards;
    _cards = all.sublist(max(0, all.length - MatchFinale.maxCards));
    final random = Random(3);
    _flecks = [for (final burst in _bursts) ...burst.create(random)];
  }

  List<Burst> get _bursts => switch (widget.outcome) {
    MatchOutcome.win => const [
      Burst(
        130,
        [
          FleckShape.box,
          FleckShape.box,
          FleckShape.disc,
          FleckShape.star,
        ],
        [
          Color(0xFFFFD257),
          Color(0xFFFF5F7A),
          Color(0xFF42A5F5),
          Color(0xFF6BE35A),
          Color(0xFFC084FC),
          Colors.white,
        ],
        speed: 4.2,
        gravity: 2.2,
        up: 1.4,
        life: 2.6,
        drag: 1.1,
        spin: 12,
      ),
    ],
    MatchOutcome.draw => const [
      Burst(
        90,
        [FleckShape.box, FleckShape.disc],
        [humanColor, systemColor, Colors.white],
        speed: 3.8,
        gravity: 2.2,
        up: 1.2,
        life: 2.4,
        drag: 1.1,
        spin: 12,
      ),
    ],
    MatchOutcome.lose => const [
      Burst(
        22,
        [FleckShape.spark],
        [Color(0xFFD6FFB0), Colors.white, Color(0xFF9BE04A)],
        size: 0.045,
        speed: 0.9,
        gravity: -0.5,
        life: 2.2,
        spin: 2,
      ),
    ],
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _done = true;
    } else if (_controller.status == AnimationStatus.dismissed && !_done) {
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
    if (_felt || _seconds < _reveal) return;
    _felt = true;
    if (_lost) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.heavyImpact();
    }
  }

  /// Al tocarla se adelanta hasta el desvanecido.
  void _skip() {
    final last = 1 - _fade / _total;
    if (_controller.value < last) {
      _controller.forward(from: last).whenComplete(_finish);
    }
  }

  static final double _total = MatchFinale.duration.inMilliseconds / 1000;

  double get _seconds => _controller.value * _total;

  /// Avance de 0 a 1 entre los segundos [from] y [to].
  static double _span(
    double t,
    double from,
    double to, [
    Curve curve = Curves.linear,
  ]) => curve.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    if (_done) return const SizedBox.shrink();
    return Semantics(
      label: _title,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _skip,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            return ClipRect(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => _scene(size, _seconds),
              ),
            );
          },
        ),
      ),
    );
  }

  String get _title => switch (widget.outcome) {
    MatchOutcome.win => 'You win!',
    MatchOutcome.lose => 'You lose. Play again?',
    MatchOutcome.draw => "It's a draw!",
  };

  Color get _accent => switch (widget.outcome) {
    MatchOutcome.win => const Color(0xFFFFD740),
    MatchOutcome.lose => const Color(0xFFB8F08A),
    MatchOutcome.draw => const Color(0xFFCFE8FF),
  };

  Widget _scene(Size size, double t) {
    // Unidad de la escena: el alto de una carta de tamaño normal.
    final unit = min(size.height / 2.75, size.width / 2.05);
    final center = Offset(size.width / 2, size.height * 0.54);
    final fade = 1 - _span(t, _total - _fade, _total);
    final titleAt = _lost ? 1.5 : _reveal + 0.3;
    return Opacity(
      opacity: fade,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          CustomPaint(
            painter: _BackPainter(
              seconds: t,
              reveal: _reveal,
              center: center,
              unit: unit,
              outcome: widget.outcome,
            ),
          ),
          if (_lost)
            ..._pile(center, unit, size.width / unit, t)
          else if (t < _reveal)
            ..._spiral(center, unit, size.width / unit, t),
          CustomPaint(
            painter: _FrontPainter(
              seconds: t,
              reveal: _reveal,
              center: center,
              unit: unit,
              wide: size.width / unit,
              outcome: widget.outcome,
              flecks: _flecks,
              pile: _cards.length,
            ),
          ),
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Opacity(
              opacity: _span(t, titleAt, titleAt + 0.2),
              child: Transform.scale(
                scale:
                    0.6 +
                    0.4 * _span(t, titleAt, titleAt + 0.4, Curves.easeOutBack),
                child: Center(child: _titleTag()),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _titleTag() => ExcludeSemantics(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black87,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _accent, width: 3),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          _title,
          style: TextStyle(
            color: _accent,
            fontSize: 26,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    ),
  );

  Widget _card(
    int i,
    Offset at,
    double height, {
    double tiltX = 0,
    double tiltY = 0,
    double angle = 0,
    double depth = 0,
  }) {
    final width = height * cardAspectRatio;
    return Positioned(
      left: at.dx - width / 2,
      top: at.dy - height / 2,
      width: width,
      height: height,
      child: Card3D(
        width: width,
        height: height,
        tiltX: tiltX,
        tiltY: tiltY,
        angle: angle,
        depth: depth,
        child: CardView(
          card: _cards[i],
          catalog: widget.catalog,
          height: height,
        ),
      ),
    );
  }

  /// Las cartas ganadas giran en espiral y se juntan en el centro.
  List<Widget> _spiral(Offset center, double unit, double wide, double t) {
    final pull = _span(t, 0.55, _reveal, Curves.easeInCubic);
    final radius = min(1.0, wide * 0.36) * 0.9 * (1 - pull);
    return [
      for (var i = 0; i < _cards.length; i++)
        () {
          final enter = _span(
            t,
            i * 0.06,
            0.4 + i * 0.06,
            Curves.easeOutCubic,
          );
          final a = i / _cards.length * 2 * pi + t * 1.1 + pull * pull * 7;
          return _card(
            i,
            center +
                Offset(cos(a) * radius, sin(a) * radius + (1 - enter) * 2.6) *
                    unit,
            (0.62 - 0.5 * pull) * unit,
            tiltY: pull * 6 + (1 - enter) * 2,
            tiltX: 0.2 * sin(a),
            angle: a + pi / 2,
          );
        }(),
    ];
  }

  /// Al perder, las cartas desordenadas se apilan solas.
  List<Widget> _pile(Offset center, double unit, double wide, double t) => [
    for (var i = 0; i < _cards.length; i++)
      () {
        final p = _span(
          t,
          0.05 + i * 0.09,
          0.75 + i * 0.09,
          Curves.easeInOutCubic,
        );
        final from = Offset(
          _vary(i) * wide * 0.42,
          -0.1 + _vary(i + 30) * 0.7,
        );
        final to = Offset(0, 0.62 - i * 0.026);
        return _card(
          i,
          center + Offset.lerp(from, to, p)! * unit,
          1.05 * unit,
          // Acostadas, con el borde de abajo hacia el que mira.
          tiltX: _vary(i + 9) * 0.5 * (1 - p) + 1.12 * p,
          tiltY: _vary(i + 5) * 0.8 * (1 - p),
          angle: _vary(i + 3) * 1.2 * (1 - p) + _vary(i + 20) * 0.07 * p,
        );
      }(),
  ];
}

/// Fondo: la mesa se oscurece y quedan la luz y los rayos.
class _BackPainter extends CustomPainter {
  const _BackPainter({
    required this.seconds,
    required this.reveal,
    required this.center,
    required this.unit,
    required this.outcome,
  });

  final double seconds;
  final double reveal;
  final Offset center;
  final double unit;
  final MatchOutcome outcome;

  @override
  void paint(Canvas canvas, Size size) {
    double span(double from, double to) =>
        ((seconds - from) / (to - from)).clamp(0.0, 1.0);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = const Color(0xFF0D1033).withValues(alpha: 0.82 * span(0, 0.4)),
    );
    if (outcome == MatchOutcome.lose) {
      paintHalo(
        canvas,
        center,
        unit * 1.6,
        const Color(0xFF59D980),
        0.32 * span(1.1, 2.2),
      );
      return;
    }
    if (seconds < reveal) {
      final pull = Curves.easeInCubic.transform(span(0.55, reveal));
      paintHalo(
        canvas,
        center,
        unit * (0.3 + 1.1 * pull),
        const Color(0xFFFFD973),
        0.25 + 0.65 * pull,
      );
      return;
    }
    final color = outcome == MatchOutcome.draw
        ? const Color(0xFFBFE6FF)
        : const Color(0xFFFFCC59);
    final grown = Curves.easeOut.transform(span(reveal, reveal + 0.55));
    paintRays(
      canvas,
      center,
      unit * 2.4,
      color,
      0.38 * grown,
      count: 20,
      turn: seconds * 0.12,
    );
    paintHalo(canvas, center, unit * 1.6, color, 0.42);
  }

  @override
  bool shouldRepaint(_BackPainter old) => old.seconds != seconds;
}

/// Delante: el trofeo o el brote, y las partículas.
class _FrontPainter extends CustomPainter {
  const _FrontPainter({
    required this.seconds,
    required this.reveal,
    required this.center,
    required this.unit,
    required this.wide,
    required this.outcome,
    required this.flecks,
    required this.pile,
  });

  final double seconds;
  final double reveal;
  final Offset center;
  final double unit;
  final double wide;
  final MatchOutcome outcome;
  final List<Fleck> flecks;
  final int pile;

  double _span(double from, double to, [Curve curve = Curves.linear]) =>
      curve.transform(((seconds - from) / (to - from)).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    if (outcome == MatchOutcome.lose) {
      _sprout(canvas);
      paintFlecks(
        canvas,
        flecks,
        seconds - reveal,
        center + Offset(0, unit * 0.1),
        unit,
      );
      return;
    }
    if (seconds < reveal) return;
    final since = seconds - reveal;
    final grown = _span(reveal, reveal + 0.55, Curves.easeOutBack);
    final flash = 1 - _span(reveal, reveal + 0.5);
    final slow = 1 - _span(reveal, reveal + 1.6);
    final spin = slow * slow * 9 + sin(since * 0.8) * 0.45;
    final float = sin(since * 1.6) * 0.03;
    final big = min(1.0, wide / 1.9);
    if (outcome == MatchOutcome.draw) {
      final x = min(0.52, wide * 0.24);
      for (final (side, tint) in const [
        (-1.0, Color(0xFF52ADFF)),
        (1.0, Color(0xFFFF6B66)),
      ]) {
        paintTrophy(
          canvas,
          at: center + Offset(side * x, 0.02 - float * side) * unit,
          unit: unit * big * grown,
          spin: spin * side,
          tint: tint,
          angle: side * -0.07,
          glow: flash * 0.8,
        );
      }
    } else {
      paintTrophy(
        canvas,
        at: center + Offset(0, 0.05 - float) * unit,
        unit: unit * 1.36 * big * grown,
        spin: spin,
        tint: const Color(0xFFFFC238),
        glow: flash * 0.9,
      );
    }
    paintFlecks(canvas, flecks, since, center, unit);
    // Un solo destello suave, justo cuando aparece.
    paintHalo(canvas, center, unit * 2, const Color(0xFFFFF2CC), flash * 0.6);
  }

  void _sprout(Canvas canvas) {
    final stem = _span(1.35, 2.35, Curves.easeOutBack);
    if (stem <= 0) return;
    final ground = 0.62 - pile * 0.026;
    Offset at(double x, double y) => center + Offset(x, y) * unit;
    final points = [
      for (var i = 0; i <= 10; i++)
        Offset(
          sin(i / 10 * 2 + seconds * 0.8) * 0.03 * i / 10,
          ground - i / 10 * 0.62 * stem,
        ),
    ];
    paintStroke(
      canvas,
      [for (final p in points) at(p.dx, p.dy)],
      unit * 0.045,
      const Color(0xFF4CAD33),
      1,
      add: false,
    );
    void leaf(Offset from, double size, double side, double grown) {
      if (grown <= 0) return;
      const steps = 14;
      final batch = TriangleBatch();
      final sway = 0.12 * sin(seconds * 1.6 + side) * size;
      for (var i = 0; i <= steps; i++) {
        final t = i / steps;
        final x = from.dx + side * t * size * grown * 0.95;
        final y = from.dy - sin(t * 1.9) * 0.62 * size * grown;
        final width = sin(t * pi) * size * 0.3 * grown * (1 - 0.25 * t);
        for (final d in const [-1.0, 0.0, 1.0]) {
          final p = at(
            x - d * side * width * 0.55 + sway * t * 0.2,
            y - d * width - sway * t,
          );
          final light =
              (d > 0 ? 1.0 : d < 0 ? 0.68 : 0.9) * (0.8 + 0.2 * t);
          batch.add(
            p.dx,
            p.dy,
            Color.from(
              alpha: 1,
              red: 0.38 * light,
              green: 0.82 * light,
              blue: 0.2 * light,
            ),
          );
        }
        if (i > 0) {
          final k = i * 3;
          for (final d in const [0, 1]) {
            batch
              ..triangle(k - 3 + d, k + d, k - 2 + d)
              ..triangle(k + d, k + 1 + d, k - 2 + d);
          }
        }
      }
      batch.draw(canvas);
    }

    leaf(points.last, 0.62, 1, _span(1.6, 2.6, Curves.easeOutBack));
    leaf(points.last, 0.62, -1, _span(1.72, 2.72, Curves.easeOutBack));
    leaf(points[5], 0.3, 1, _span(1.9, 2.8, Curves.easeOutBack));
  }

  @override
  bool shouldRepaint(_FrontPainter old) => old.seconds != seconds;
}
