import 'dart:math';

import 'package:flutter/material.dart';
import 'package:game_engine/game_engine.dart';

import '../../../../core/effects/fx_canvas.dart';

/// Trazo propio del impacto de una Class.
enum ClashMark {
  /// Solo las partículas.
  none,

  /// Tres garras.
  claws,

  /// Dos cortes cruzados.
  cross,

  /// Relámpagos.
  bolts,

  /// Líneas de velocidad.
  speed,

  /// Onda y rayos.
  nova,

  /// Círculo mágico con una estrella.
  circle,

  /// Órbitas, como un átomo.
  orbits,

  /// Manchas.
  splat,
}

/// Cómo se ve el golpe de una Creature: color, trazo y partículas.
class ClashEffect {
  /// Crea el efecto.
  const ClashEffect(this.color, this.bursts, {this.mark = ClashMark.none});

  /// Color de la luz del golpe.
  final Color color;

  /// Partículas que saltan.
  final List<Burst> bursts;

  /// Trazo que lo acompaña.
  final ClashMark mark;

  /// Efecto de [cardClass]. Las Class vienen del catálogo y el profesor puede
  /// agregar otras (RF-02): a esas les toca un golpe genérico, siempre del
  /// mismo color para la misma Class.
  static ClashEffect of(CardClass cardClass) =>
      _byClass[cardClass.name] ?? _generic(cardClass.name);

  /// Rebote de un Tie: chispas ámbar.
  static const tie = ClashEffect(
    Color(0xFFFFD740),
    [
      Burst(
        54,
        [FleckShape.spark],
        [Color(0xFFFFD740), Colors.white, Color(0xFFFF9F2E)],
        size: 0.055,
        speed: 3,
        gravity: 3,
      ),
    ],
    mark: ClashMark.speed,
  );

  static ClashEffect _generic(String name) {
    final hue = name.codeUnits.fold(7, (a, b) => (a * 31 + b) % 360);
    final color = HSVColor.fromAHSV(1, hue.toDouble(), 0.62, 1).toColor();
    return ClashEffect(color, [
      Burst(
        40,
        const [FleckShape.star, FleckShape.disc],
        [color, Colors.white],
        size: 0.055,
      ),
    ], mark: ClashMark.nova);
  }

  static const _byClass = <String, ClashEffect>{
    'Builder': ClashEffect(Color(0xFFFF9F2E), [
      Burst(
        24,
        [FleckShape.hex],
        [Color(0xFFC9D1D9), Color(0xFF8B98A5), Color(0xFFFF9F2E)],
        size: 0.055,
        gravity: 5,
      ),
      Burst(
        22,
        [FleckShape.box],
        [Color(0xFFFFCE73), Color(0xFFFF9F2E)],
        size: 0.028,
        speed: 3.2,
        gravity: 5,
      ),
    ]),
    'Smart': ClashEffect(Color(0xFF4FD8FF), [
      Burst(
        32,
        [FleckShape.triangle, FleckShape.disc],
        [Color(0xFF4FD8FF), Colors.white, Color(0xFFFFE66B)],
        size: 0.036,
        gravity: 0,
      ),
    ], mark: ClashMark.orbits),
    'Warrior': ClashEffect(Color(0xFFFF4D3D), [
      Burst(
        42,
        [FleckShape.triangle, FleckShape.box],
        [Color(0xFFFF4D3D), Color(0xFFFFB03B), Color(0xFFFFF1C9)],
        size: 0.04,
        speed: 3.5,
        gravity: 4,
      ),
    ], mark: ClashMark.cross),
    'Social': ClashEffect(Color(0xFFFF7AB8), [
      Burst(
        30,
        [FleckShape.heart],
        [Color(0xFFFF7AB8), Color(0xFFFF4F8B), Color(0xFFFFD1E5)],
        size: 0.07,
        gravity: -0.8,
        speed: 1.9,
        life: 1.3,
        spin: 3,
      ),
    ]),
    'Sporty': ClashEffect(Color(0xFF6BE35A), [
      Burst(
        28,
        [FleckShape.disc],
        [Color(0xFFE8FF5A), Colors.white, Color(0xFF6BE35A)],
        size: 0.04,
        speed: 3.1,
        gravity: 7,
        drag: 0.4,
      ),
    ], mark: ClashMark.speed),
    'Artist': ClashEffect(Color(0xFFFF5FD2), [
      Burst(
        44,
        [FleckShape.drop, FleckShape.disc],
        _paints,
        size: 0.05,
        speed: 2.8,
        gravity: 4,
      ),
    ], mark: ClashMark.splat),
    'Economic': ClashEffect(Color(0xFFFFC93C), [
      Burst(
        38,
        [FleckShape.disc],
        [Color(0xFFFFC93C), Color(0xFFFFE28A), Color(0xFFE0A010)],
        size: 0.062,
        gravity: 5.5,
        up: 1.4,
        life: 1.2,
        spin: 16,
      ),
    ]),
    'Foodie': ClashEffect(Color(0xFFFF7A3C), [
      Burst(
        42,
        [FleckShape.drop],
        _sauces,
        size: 0.055,
        speed: 2.8,
        gravity: 6,
      ),
    ], mark: ClashMark.splat),
    'Electronic': ClashEffect(Color(0xFF7AD7FF), [
      Burst(
        34,
        [FleckShape.spark],
        [Colors.white, Color(0xFF7AD7FF), Color(0xFFFFF36B)],
        size: 0.05,
        speed: 3,
        gravity: 0,
        life: 0.7,
      ),
    ], mark: ClashMark.bolts),
    'Wild': ClashEffect(Color(0xFF9BE04A), [
      Burst(
        32,
        [FleckShape.leaf],
        [Color(0xFF5FAE2E), Color(0xFF9BE04A), Color(0xFFD5A24A)],
        size: 0.078,
        gravity: 1.2,
        life: 1.3,
      ),
    ], mark: ClashMark.claws),
    'Cosmic': ClashEffect(Color(0xFFA98BFF), [
      Burst(
        34,
        [FleckShape.star],
        [
          Colors.white,
          Color(0xFFA98BFF),
          Color(0xFFFFD86B),
          Color(0xFF6BD0FF),
        ],
        size: 0.06,
        gravity: 0,
        life: 1.2,
        spin: 5,
      ),
      Burst(
        24,
        [FleckShape.disc],
        [Colors.white, Color(0xFFC9B8FF)],
        size: 0.016,
        gravity: 0,
        speed: 3,
      ),
    ], mark: ClashMark.nova),
    'Magical': ClashEffect(Color(0xFFE08BFF), [
      Burst(
        44,
        [FleckShape.spark],
        [
          Colors.white,
          Color(0xFFE08BFF),
          Color(0xFFFF9BE8),
          Color(0xFF9BF0FF),
        ],
        size: 0.07,
        gravity: -0.5,
        speed: 2,
        life: 1.4,
        spin: 3,
      ),
    ], mark: ClashMark.circle),
    'Secret': ClashEffect(Color(0xFF8F7BB8), [
      Burst(
        20,
        [FleckShape.disc],
        [Color(0xFF2B2140), Color(0xFF443560), Color(0xFF1A1428)],
        size: 0.27,
        gravity: -0.3,
        speed: 1.6,
        life: 1.2,
        drag: 2.4,
        soft: true,
      ),
      Burst(
        14,
        [FleckShape.spark],
        [Color(0xFFC9A8FF)],
        size: 0.042,
        gravity: 0,
      ),
    ]),
    'Usual': ClashEffect(Color(0xFFF2EAD8), [
      Burst(
        18,
        [FleckShape.disc],
        [Color(0xFFE8DCC4), Color(0xFFCBBB9D)],
        size: 0.22,
        gravity: 0,
        speed: 1.5,
        drag: 2.6,
        soft: true,
      ),
      Burst(
        18,
        [FleckShape.box],
        [Color(0xFFF2EAD8), Color(0xFFD9CBB0)],
        size: 0.028,
        gravity: 4,
      ),
    ]),
    'Traveler': ClashEffect(Color(0xFF4FC3F7), [
      Burst(
        28,
        [FleckShape.plane],
        [Colors.white, Color(0xFF4FC3F7), Color(0xFFFFCF5A)],
        size: 0.065,
        gravity: -0.3,
        speed: 2.5,
        life: 1.3,
        spin: 2,
      ),
    ], mark: ClashMark.speed),
  };

  static const _paints = [
    Color(0xFFFF3D7F),
    Color(0xFFFFD02E),
    Color(0xFF2EC5FF),
    Color(0xFF6BE35A),
    Color(0xFFA35BFF),
  ];
  static const _sauces = [
    Color(0xFFFF4B2B),
    Color(0xFFFF9D2E),
    Color(0xFFFFD45A),
  ];
}

/// Lo que va detrás de las cartas durante el golpe: la mesa se oscurece un
/// poco y queda la luz del impacto.
class ClashGlowPainter extends CustomPainter {
  /// Crea la capa.
  const ClashGlowPainter({
    required this.effect,
    required this.center,
    required this.unit,
    required this.focus,
    required this.progress,
  });

  /// Efecto del golpe.
  final ClashEffect effect;

  /// Dónde ocurre el impacto.
  final Offset center;

  /// Píxeles por altura de carta.
  final double unit;

  /// Cuánto se oscurece la mesa, de 0 a 1.
  final double focus;

  /// Avance del impacto: 0 al chocar, 1 al apagarse, negativo antes.
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (focus > 0) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = Colors.black.withValues(alpha: 0.42 * focus),
      );
    }
    final q = progress;
    if (q < 0 || q >= 1) return;
    paintHalo(canvas, center, unit * 1.25, effect.color, 0.75 * (1 - q));
    paintRing(
      canvas,
      center,
      unit * 1.6 * q,
      unit * (0.14 * (1 - q) + 0.025),
      effect.color,
      0.9 * (1 - q),
    );
  }

  @override
  bool shouldRepaint(ClashGlowPainter old) =>
      old.progress != progress || old.focus != focus || old.center != center;
}

/// Lo que va delante de las cartas durante el golpe: el trazo de la Class y
/// las partículas.
class ClashImpactPainter extends CustomPainter {
  /// Crea la capa.
  const ClashImpactPainter({
    required this.effect,
    required this.flecks,
    required this.center,
    required this.unit,
    required this.progress,
    required this.seconds,
    required this.downward,
  });

  /// Efecto del golpe.
  final ClashEffect effect;

  /// Partículas ya creadas.
  final List<Fleck> flecks;

  /// Dónde ocurre el impacto.
  final Offset center;

  /// Píxeles por altura de carta.
  final double unit;

  /// Avance del trazo: 0 al chocar, 1 al apagarse, negativo antes.
  final double progress;

  /// Segundos desde el choque.
  final double seconds;

  /// Si el golpe va hacia abajo (gana el rival).
  final bool downward;

  static final _noise = List<double>.generate(60, (i) {
    final x = sin(i * 127.1 + 3.7) * 43758.5;
    return x - x.floorToDouble();
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (seconds < 0) return;
    if (progress < 1) _mark(canvas);
    paintFlecks(canvas, flecks, seconds, center, unit);
    // Destello del choque.
    paintHalo(
      canvas,
      center,
      unit * 0.9,
      Colors.white,
      0.7 * (1 - progress * 6),
    );
  }

  Offset _at(double x, double y) => center + Offset(x, y) * unit;

  void _cut(Canvas canvas, Offset from, Offset to, double width, double bend) {
    final grown = min(1.0, progress * 5);
    final points = [
      for (var i = 0; i <= 16; i++)
        () {
          final t = i / 16 * grown;
          final p = Offset.lerp(from, to, t)!;
          return _at(p.dx + sin(t * pi) * bend, p.dy);
        }(),
    ];
    final a = 1 - progress * progress;
    paintStroke(canvas, points, width * 2.2 * unit, effect.color, a * 0.9);
    paintStroke(canvas, points, width * unit, Colors.white, a);
  }

  void _mark(Canvas canvas) {
    final q = progress;
    final a = 1 - q * q;
    final grown = min(1.0, q * 5);
    final flip = downward ? -1.0 : 1.0;
    switch (effect.mark) {
      case ClashMark.none:
        break;
      case ClashMark.claws:
        for (final k in const [-1, 0, 1]) {
          _cut(
            canvas,
            Offset(k * 0.26 - 0.3, -0.54 * flip),
            Offset(k * 0.26 + 0.26, 0.48 * flip),
            0.04,
            0.12,
          );
        }
      case ClashMark.cross:
        _cut(canvas, const Offset(-0.8, -0.5), const Offset(0.8, 0.5), 0.06, 0);
        if (q > 0.08) {
          _cut(
            canvas,
            const Offset(0.8, -0.5),
            const Offset(-0.8, 0.5),
            0.06,
            0,
          );
        }
      case ClashMark.bolts:
        for (var k = 0; k < 6; k++) {
          final t = k / 6 * 2 * pi + 0.4;
          // Cambian de forma varias veces mientras duran.
          final frame = (seconds * 24).floor();
          final points = [
            for (var i = 0; i <= 9; i++)
              () {
                final r = 0.07 + i / 9 * grown;
                final j = i % 9 == 0
                    ? 0.0
                    : (_noise[(k * 9 + i + frame) % 60] - 0.5) * 0.26;
                return _at(
                  cos(t) * r - sin(t) * j,
                  sin(t) * r + cos(t) * j,
                );
              }(),
          ];
          paintStroke(canvas, points, 0.048 * unit, effect.color, a * 0.9);
          paintStroke(canvas, points, 0.019 * unit, Colors.white, a);
        }
      case ClashMark.speed:
        for (var k = 0; k < 18; k++) {
          final t = _noise[k] * 2 * pi;
          final r = 0.3 + _noise[k + 20] * 0.35 + grown * 0.6;
          final from = Offset(cos(t), sin(t)) * r;
          final to = Offset(cos(t), sin(t)) * (r + 0.38);
          paintStroke(
            canvas,
            [
              _at(from.dx, from.dy),
              _at((from.dx + to.dx) / 2, (from.dy + to.dy) / 2),
              _at(to.dx, to.dy),
            ],
            0.026 * unit,
            k % 3 == 0 ? Colors.white : effect.color,
            a,
          );
        }
      case ClashMark.nova:
        paintRing(
          canvas,
          center,
          (0.18 + grown * 0.42 + q * 0.75) * unit,
          0.1 * unit,
          effect.color,
          a,
        );
        paintRays(
          canvas,
          center,
          1.25 * grown * unit,
          effect.color,
          a * 0.6,
          count: 12,
          turn: seconds,
        );
      case ClashMark.circle:
        final r = 0.64 * Curves.easeOutBack.transform(min(1.0, q * 4));
        paintRing(canvas, center, r * unit, 0.03 * unit, effect.color, a);
        paintRing(
          canvas,
          center,
          r * 0.82 * unit,
          0.017 * unit,
          Colors.white,
          a * 0.8,
        );
        for (var k = 0; k < 2; k++) {
          final corners = [
            for (var i = 0; i <= 3; i++)
              Offset(
                    cos(i / 3 * 2 * pi + k * pi / 3 + q * 2),
                    sin(i / 3 * 2 * pi + k * pi / 3 + q * 2),
                  ) *
                  r *
                  0.8,
          ];
          for (var i = 0; i < 3; i++) {
            final middle = (corners[i] + corners[i + 1]) / 2;
            paintStroke(
              canvas,
              [
                for (final p in [corners[i], middle, corners[i + 1]])
                  _at(p.dx, p.dy),
              ],
              0.022 * unit,
              effect.color,
              a,
            );
          }
        }
      case ClashMark.orbits:
        for (var k = 0; k < 3; k++) {
          final u = k * pi / 3;
          final points = [
            for (var i = 0; i <= 40; i++)
              () {
                final t = i / 40 * 2 * pi * grown + q * 4;
                final x = cos(t) * 0.8;
                final y = sin(t) * 0.26;
                return _at(
                  x * cos(u) - y * sin(u),
                  x * sin(u) + y * cos(u),
                );
              }(),
          ];
          paintStroke(
            canvas,
            points,
            0.026 * unit,
            k == 0 ? Colors.white : effect.color,
            a,
          );
        }
      case ClashMark.splat:
        final colors = effect.bursts.first.colors;
        final batch = TriangleBatch();
        for (var k = 0; k < 9; k++) {
          final t = _noise[k] * 2 * pi;
          final d = (0.2 + _noise[k + 9] * 0.55) * grown;
          final r = (0.085 + _noise[k + 18] * 0.13) * grown;
          final color = colors[k % colors.length].withValues(alpha: a);
          final middle = _at(cos(t) * d, sin(t) * d);
          final first = batch.add(middle.dx, middle.dy, color);
          const steps = 48;
          for (var i = 0; i <= steps; i++) {
            final u = i / steps * 2 * pi;
            final rr = r * (1 + 0.13 * sin(u * 5 + k * 2) + 0.06 * sin(u * 8 + k));
            // La mancha chorrea un poco hacia abajo.
            final drip = max(0.0, sin(u)) * q * 0.75 * r;
            batch.add(
              middle.dx + cos(u) * rr * unit,
              middle.dy + (sin(u) * rr + drip) * unit,
              color,
            );
            if (i > 0) batch.triangle(first, first + i, first + i + 1);
          }
        }
        batch.draw(canvas);
    }
  }

  @override
  bool shouldRepaint(ClashImpactPainter old) =>
      old.seconds != seconds || old.center != center || old.unit != unit;
}
