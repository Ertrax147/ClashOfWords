import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

// Piezas para dibujar efectos de luz y partículas. Todo son triángulos con
// color por vértice, sin imágenes ni dependencias.

/// Junta triángulos con color y los dibuja de una vez.
class TriangleBatch {
  final List<double> _positions = [];
  final List<int> _colors = [];
  final List<int> _indices = [];

  /// Cuántos vértices lleva.
  int get length => _colors.length;

  /// Agrega un vértice y devuelve su número.
  int add(double x, double y, Color color) {
    _positions
      ..add(x)
      ..add(y);
    _colors.add(color.toARGB32());
    return _colors.length - 1;
  }

  /// Une tres vértices.
  void triangle(int a, int b, int c) => _indices
    ..add(a)
    ..add(b)
    ..add(c);

  /// Dibuja lo juntado y queda vacío. Con [add], la luz se suma al fondo.
  void draw(Canvas canvas, {bool add = false}) {
    if (_indices.isNotEmpty) {
      final vertices = ui.Vertices.raw(
        ui.VertexMode.triangles,
        Float32List.fromList(_positions),
        colors: Int32List.fromList(_colors),
        indices: Uint16List.fromList(_indices),
      );
      final paint = Paint()..color = const Color(0xFFFFFFFF);
      if (add) paint.blendMode = BlendMode.plus;
      canvas.drawVertices(vertices, BlendMode.modulate, paint);
      vertices.dispose();
    }
    _positions.clear();
    _colors.clear();
    _indices.clear();
  }
}

double _unit(double x) => x.clamp(0.0, 1.0);

/// Disco de luz que se apaga hacia el borde.
void paintHalo(Canvas canvas, Offset at, double radius, Color color, double a) {
  if (a <= 0.004 || radius <= 0) return;
  canvas.drawCircle(
    at,
    radius,
    Paint()
      ..blendMode = BlendMode.plus
      ..shader = ui.Gradient.radial(at, radius, [
        color.withValues(alpha: _unit(a)),
        color.withValues(alpha: 0),
      ]),
  );
}

/// Aro de luz de bordes suaves.
void paintRing(
  Canvas canvas,
  Offset at,
  double radius,
  double width,
  Color color,
  double a,
) {
  if (a <= 0.004 || radius <= 0) return;
  const steps = 56;
  final batch = TriangleBatch();
  final lit = color.withValues(alpha: _unit(a));
  final off = color.withValues(alpha: 0);
  for (var i = 0; i <= steps; i++) {
    final t = i / steps * 2 * pi;
    for (final side in const [-1, 0, 1]) {
      final r = max(0.0, radius + side * width);
      batch.add(at.dx + cos(t) * r, at.dy + sin(t) * r, side == 0 ? lit : off);
    }
    if (i > 0) _joinStrip(batch, i);
  }
  batch.draw(canvas, add: true);
}

/// Une la fila [i] de tres vértices con la anterior.
void _joinStrip(TriangleBatch batch, int i) {
  final k = i * 3;
  for (final d in const [0, 1]) {
    batch
      ..triangle(k - 3 + d, k + d, k - 2 + d)
      ..triangle(k + d, k + 1 + d, k - 2 + d);
  }
}

/// Rayos que salen de un punto; [turn] los gira.
void paintRays(
  Canvas canvas,
  Offset at,
  double radius,
  Color color,
  double a, {
  int count = 16,
  double turn = 0,
}) {
  if (a <= 0.004 || radius <= 0) return;
  final batch = TriangleBatch();
  final lit = color.withValues(alpha: _unit(a));
  final off = color.withValues(alpha: 0);
  for (var i = 0; i < count; i++) {
    final t = i / count * 2 * pi + turn;
    final half = pi / count * 0.5;
    final r = radius * (1 + 0.15 * sin(i * 1.7 + turn * 4));
    batch.triangle(
      batch.add(at.dx, at.dy, lit),
      batch.add(at.dx + cos(t - half) * r, at.dy + sin(t - half) * r, off),
      batch.add(at.dx + cos(t + half) * r, at.dy + sin(t + half) * r, off),
    );
  }
  batch.draw(canvas, add: true);
}

/// Trazo de luz que se afina en las puntas.
void paintStroke(
  Canvas canvas,
  List<Offset> points,
  double width,
  Color color,
  double a, {
  bool add = true,
}) {
  if (a <= 0.004 || points.length < 2) return;
  final batch = TriangleBatch();
  final last = points.length - 1;
  final lit = color.withValues(alpha: _unit(a));
  final off = color.withValues(alpha: 0);
  for (var i = 0; i <= last; i++) {
    final delta = points[min(last, i + 1)] - points[max(0, i - 1)];
    final length = delta.distance == 0 ? 1.0 : delta.distance;
    final w = width * sin(pi * (i / last).clamp(0.04, 0.96));
    final normal = Offset(-delta.dy / length, delta.dx / length) * w;
    for (final side in const [-1, 0, 1]) {
      final p = points[i] + normal * side.toDouble();
      batch.add(p.dx, p.dy, side == 0 ? lit : off);
    }
    if (i > 0) _joinStrip(batch, i);
  }
  batch.draw(canvas, add: add);
}

/// Forma de una partícula.
enum FleckShape {
  /// Estrella de cinco puntas.
  star,

  /// Destello de cuatro puntas.
  spark,

  /// Tuerca hexagonal.
  hex,

  /// Disco: moneda, pelota o burbuja.
  disc,

  /// Triángulo.
  triangle,

  /// Hoja.
  leaf,

  /// Gota.
  drop,

  /// Papelito rectangular.
  box,

  /// Corazón.
  heart,

  /// Avión de papel.
  plane;

  /// Contorno en una caja de radio 1, con la punta hacia arriba.
  List<Offset> get outline => _outlines[this]!;
}

List<Offset> _polygon(int n, double Function(int i, double t) radius) =>
    List.generate(n, (i) {
      final t = i / n * 2 * pi - pi / 2;
      return Offset(cos(t), sin(t)) * radius(i, t);
    });

final _outlines = <FleckShape, List<Offset>>{
  FleckShape.star: _polygon(10, (i, _) => i.isOdd ? 0.42 : 1),
  FleckShape.spark: _polygon(8, (i, _) => i.isOdd ? 0.2 : 1),
  FleckShape.hex: _polygon(6, (_, _) => 1),
  FleckShape.disc: _polygon(16, (_, _) => 1),
  FleckShape.triangle: _polygon(3, (_, _) => 1),
  FleckShape.leaf: _polygon(16, (_, t) {
    final s = sin(t).abs();
    return 0.32 + 0.68 * s * s * s;
  }),
  FleckShape.drop: _polygon(16, (_, t) {
    final s = -sin(t);
    return s > 0.3 ? 0.55 + pow(s, 7) * 0.75 : 0.62;
  }),
  FleckShape.box: const [
    Offset(0.8, 0.45),
    Offset(-0.8, 0.45),
    Offset(-0.8, -0.45),
    Offset(0.8, -0.45),
  ],
  FleckShape.heart: List.generate(24, (i) {
    final t = i / 24 * 2 * pi;
    final s = sin(t);
    return Offset(
      s * s * s * 0.95,
      -(13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t)) / 17,
    );
  }),
  FleckShape.plane: const [
    Offset(0, -1),
    Offset(-0.75, 0.8),
    Offset(0, 0.4),
    Offset(0.75, 0.8),
  ],
};

/// Un estallido de partículas iguales en carácter: cuántas, qué formas y
/// colores, y cómo vuelan. Las medidas van en alturas de carta.
class Burst {
  /// Describe el estallido.
  const Burst(
    this.count,
    this.shapes,
    this.colors, {
    this.speed = 2.4,
    this.gravity = 2.6,
    this.size = 0.05,
    this.life = 1,
    this.drag = 1.2,
    this.up = 0.3,
    this.spread = 0.1,
    this.spin = 9,
    this.soft = false,
  });

  /// Cantidad de partículas.
  final int count;

  /// Formas entre las que se elige.
  final List<FleckShape> shapes;

  /// Colores entre los que se elige.
  final List<Color> colors;

  /// Rapidez con que salen, por segundo.
  final double speed;

  /// Caída; negativa si suben.
  final double gravity;

  /// Tamaño de cada una.
  final double size;

  /// Segundos que duran.
  final double life;

  /// Freno del aire.
  final double drag;

  /// Impulso extra hacia arriba.
  final double up;

  /// Qué tan repartidas nacen alrededor del centro.
  final double spread;

  /// Cuánto giran.
  final double spin;

  /// Si son nubes difusas que crecen, como humo o polvo.
  final bool soft;

  /// Crea las partículas con [random].
  List<Fleck> create(Random random) {
    double side() => random.nextDouble() * 2 - 1;
    return List.generate(count, (_) {
      final t = random.nextDouble() * 2 * pi;
      final v = speed * (0.35 + 0.65 * random.nextDouble());
      return Fleck._(
        burst: this,
        shape: shapes[random.nextInt(shapes.length)],
        color: colors[random.nextInt(colors.length)],
        start: Offset(side(), side()) * spread,
        velocity: Offset(cos(t) * v, sin(t) * v - up),
        size: size * (0.55 + 0.9 * random.nextDouble()),
        life: life * (0.6 + 0.6 * random.nextDouble()),
        angle: random.nextDouble() * 6,
        spin: side() * spin,
      );
    });
  }
}

/// Una partícula. Su posición se calcula directo del tiempo, así que la misma
/// animación siempre se ve igual aunque se salte un cuadro.
class Fleck {
  const Fleck._({
    required this.burst,
    required this.shape,
    required this.color,
    required this.start,
    required this.velocity,
    required this.size,
    required this.life,
    required this.angle,
    required this.spin,
  });

  /// Estallido del que salió.
  final Burst burst;

  /// Forma.
  final FleckShape shape;

  /// Color.
  final Color color;

  /// Dónde nace, desde el centro del estallido.
  final Offset start;

  /// Velocidad inicial.
  final Offset velocity;

  /// Tamaño.
  final double size;

  /// Segundos que dura.
  final double life;

  /// Giro inicial.
  final double angle;

  /// Velocidad de giro.
  final double spin;

  /// Dónde está a los [t] segundos.
  Offset at(double t) {
    final d = burst.drag;
    final slow = (1 - exp(-d * t)) / d;
    return start +
        velocity * slow +
        Offset(0, burst.gravity / d * (t - slow));
  }
}

/// Dibuja [flecks] a los [t] segundos, con el centro en [origin] y [unit]
/// píxeles por altura de carta.
void paintFlecks(
  Canvas canvas,
  List<Fleck> flecks,
  double t,
  Offset origin,
  double unit,
) {
  if (t < 0) return;
  final batch = TriangleBatch();
  for (final fleck in flecks) {
    final left = 1 - t / fleck.life;
    if (left <= 0) continue;
    final soft = fleck.burst.soft;
    final at = origin + fleck.at(t) * unit;
    final angle = fleck.angle + fleck.spin * t;
    // Al dar vueltas se ve de canto por momentos.
    final turn = soft ? 1.0 : cos(angle * 1.3).abs();
    final radius = fleck.size * unit * (soft ? 1 + 1.4 * (1 - left) : 1);
    final alpha = _unit(left * 2.4) * (soft ? 0.55 : 1);
    final light = 0.65 + 0.35 * turn;
    final edge = Color.lerp(
      Colors.black,
      fleck.color,
      light,
    )!.withValues(alpha: soft ? 0 : alpha);
    final middle = Color.lerp(
      fleck.color,
      Colors.white,
      soft ? 0 : 0.2 * turn,
    )!.withValues(alpha: alpha);
    final center = batch.add(at.dx, at.dy, middle);
    final outline = fleck.shape.outline;
    final c = cos(angle);
    final s = sin(angle);
    for (final p in outline) {
      final x = p.dx * radius * max(0.12, turn);
      final y = p.dy * radius;
      batch.add(at.dx + x * c - y * s, at.dy + x * s + y * c, edge);
    }
    for (var i = 0; i < outline.length; i++) {
      batch.triangle(
        center,
        center + 1 + i,
        center + 1 + (i + 1) % outline.length,
      );
    }
    // Los índices son de 16 bits: se dibuja antes de pasarse.
    if (batch.length > 60000) batch.draw(canvas);
  }
  batch.draw(canvas);
}
