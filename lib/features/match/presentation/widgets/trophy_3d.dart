import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../core/effects/fx_canvas.dart';

// Trofeo 3D: la copa y la base son un perfil que gira alrededor de un eje; las
// asas son tubos y la estrella va pegada a la copa. El eje Y apunta hacia
// arriba y el trofeo mide cerca de 1,4 de alto.

enum _Part { metal, wood, inside, star }

class _Vertex {
  const _Vertex(this.x, this.y, this.z, this.nx, this.ny, this.nz, this.part);

  final double x;
  final double y;
  final double z;
  final double nx;
  final double ny;
  final double nz;
  final _Part part;
}

class _Mesh {
  _Mesh() {
    _lathe();
    _handles();
    _star();
  }

  final vertices = <_Vertex>[];
  final faces = <(int, int, int)>[];

  static const _around = 32;

  /// Radio y altura de cada anillo, de la base al fondo de la copa.
  static const _profile = <(double, double, _Part)>[
    (0, -0.66, _Part.wood),
    (0.36, -0.66, _Part.wood),
    (0.36, -0.52, _Part.wood),
    (0.33, -0.5, _Part.wood),
    (0.27, -0.48, _Part.metal),
    (0.2, -0.42, _Part.metal),
    (0.085, -0.36, _Part.metal),
    (0.06, -0.24, _Part.metal),
    (0.115, -0.16, _Part.metal),
    (0.115, -0.12, _Part.metal),
    (0.06, -0.05, _Part.metal),
    (0.17, 0, _Part.metal),
    (0.31, 0.1, _Part.metal),
    (0.4, 0.26, _Part.metal),
    (0.44, 0.46, _Part.metal),
    (0.455, 0.64, _Part.metal),
    (0.49, 0.67, _Part.metal),
    (0.49, 0.7, _Part.metal),
    (0.44, 0.7, _Part.metal),
    (0.4, 0.5, _Part.inside),
    (0.3, 0.25, _Part.inside),
    (0, 0.12, _Part.inside),
  ];

  int _add(_Vertex v) {
    vertices.add(v);
    return vertices.length - 1;
  }

  void _lathe() {
    final rings = <List<int>>[];
    for (var j = 0; j < _profile.length; j++) {
      final (r, y, part) = _profile[j];
      final (r0, y0, _) = _profile[max(0, j - 1)];
      final (r1, y1, _) = _profile[min(_profile.length - 1, j + 1)];
      final dr = r1 - r0;
      final dy = y1 - y0;
      final length = max(1e-6, sqrt(dr * dr + dy * dy));
      rings.add([
        for (var i = 0; i < _around; i++)
          () {
            final t = i / _around * 2 * pi;
            return _add(
              _Vertex(
                cos(t) * r,
                y,
                sin(t) * r,
                cos(t) * dy / length,
                -dr / length,
                sin(t) * dy / length,
                part,
              ),
            );
          }(),
      ]);
    }
    for (var j = 0; j < rings.length - 1; j++) {
      for (var i = 0; i < _around; i++) {
        final k = (i + 1) % _around;
        faces
          ..add((rings[j][i], rings[j][k], rings[j + 1][i]))
          ..add((rings[j][k], rings[j + 1][k], rings[j + 1][i]));
      }
    }
  }

  void _handles() {
    const steps = 16;
    const sides = 8;
    for (final side in const [-1.0, 1.0]) {
      final rings = <List<int>>[];
      for (var i = 0; i <= steps; i++) {
        final t = -pi * 0.62 + pi * 1.22 * i / steps;
        final cx = side * (0.42 + cos(t) * 0.24);
        final cy = 0.4 + sin(t) * 0.23;
        rings.add([
          for (var q = 0; q < sides; q++)
            () {
              final u = q / sides * 2 * pi;
              final nx = side * cos(t) * cos(u);
              final ny = sin(t) * cos(u);
              final nz = sin(u);
              return _add(
                _Vertex(
                  cx + nx * 0.036,
                  cy + ny * 0.036,
                  nz * 0.036,
                  nx,
                  ny,
                  nz,
                  _Part.metal,
                ),
              );
            }(),
        ]);
      }
      for (var i = 0; i < steps; i++) {
        for (var q = 0; q < sides; q++) {
          final r = (q + 1) % sides;
          final a = (rings[i][q], rings[i + 1][q], rings[i][r]);
          final b = (rings[i][r], rings[i + 1][q], rings[i + 1][r]);
          faces
            ..add(side > 0 ? a : (a.$1, a.$3, a.$2))
            ..add(side > 0 ? b : (b.$1, b.$3, b.$2));
        }
      }
    }
  }

  void _star() {
    final center = _add(const _Vertex(0, 0.36, 0.47, 0, 0, 1, _Part.star));
    final points = [
      for (final p in FleckShape.star.outline)
        () {
          final y = 0.36 - p.dy * 0.15;
          final r = 0.42 + (y - 0.26) * 0.2;
          final t = p.dx * 0.15 / r;
          return _add(
            _Vertex(
              sin(t) * r,
              y,
              cos(t) * r + 0.004,
              sin(t) * 0.5 + p.dx * 0.4,
              -p.dy * 0.4,
              cos(t),
              _Part.star,
            ),
          );
        }(),
    ];
    for (var i = 0; i < points.length; i++) {
      faces.add((center, points[i], points[(i + 1) % points.length]));
    }
  }
}

final _mesh = _Mesh();

double _bell(double x) => exp(-x * x);

/// Dibuja el trofeo de color [tint] con el centro en [at] y [unit] píxeles
/// por unidad. [spin] lo gira sobre su eje, [lean] lo inclina hacia el que
/// mira y [glow], de 0 a 1, lo enciende.
void paintTrophy(
  Canvas canvas, {
  required Offset at,
  required double unit,
  required double spin,
  required Color tint,
  double lean = 0.18,
  double angle = 0,
  double glow = 0,
}) {
  if (unit <= 0) return;
  const camera = 5.0;
  final cs = cos(spin);
  final ss = sin(spin);
  final cl = cos(lean);
  final sl = sin(lean);
  final ca = cos(angle);
  final sa = sin(angle);
  (double, double, double) turn(double x, double y, double z) {
    final x1 = x * cs + z * ss;
    final z1 = -x * ss + z * cs;
    final y1 = y * cl - z1 * sl;
    final z2 = y * sl + z1 * cl;
    return (x1 * ca - y1 * sa, x1 * sa + y1 * ca, z2);
  }

  final count = _mesh.vertices.length;
  final xs = List<double>.filled(count, 0);
  final ys = List<double>.filled(count, 0);
  final zs = List<double>.filled(count, 0);
  final base = TriangleBatch();
  final shine = TriangleBatch();
  for (var i = 0; i < count; i++) {
    final v = _mesh.vertices[i];
    final (px, py, pz) = turn(v.x, v.y, v.z);
    final f = camera / (camera - pz) * unit;
    xs[i] = at.dx + px * f;
    ys[i] = at.dy - py * f;
    zs[i] = pz;
    final (rx0, ry0, rz0) = turn(v.nx, v.ny, v.nz);
    final length = max(1e-6, sqrt(rx0 * rx0 + ry0 * ry0 + rz0 * rz0));
    final x = rx0 / length;
    final y = ry0 / length;
    final z = rz0 / length;
    final diffuse = max(0.0, -0.3 * x + 0.5 * y + 0.8 * z);
    // Reflejo de un horizonte claro y de dos luces de estudio.
    final rx = 2 * z * x;
    final ry = 2 * z * y;
    final horizon = 1 / (1 + exp(-10 * (ry + 0.05 + 0.25 * x)));
    final gleam =
        _bell((rx + 0.6) / 0.14) * 0.75 +
        _bell((rx - 0.75) / 0.09) * 0.5 +
        pow(max(0.0, -0.17 * x + 0.27 * y + 0.95 * z), 60) * 0.9;
    final Color color;
    if (v.part == _Part.wood) {
      final k = 0.16 + 0.4 * diffuse;
      color = Color.from(alpha: 1, red: k * 1.05, green: k * 0.62, blue: k * 0.42);
    } else {
      final k =
          (v.part == _Part.inside ? 0.35 : 1) *
          (0.3 + 0.42 * diffuse + 0.36 * horizon) *
          1.12;
      final extra = v.part == _Part.star ? 0.22 : 0.0;
      double channel(double c) =>
          (pow(c, 1.25) * k + extra).toDouble().clamp(0.0, 1.0);
      color = Color.from(
        alpha: 1,
        red: channel(tint.r),
        green: channel(tint.g),
        blue: channel(tint.b),
      );
    }
    base.add(xs[i], ys[i], color);
    final strength =
        (v.part == _Part.wood || v.part == _Part.inside ? 0.28 : 1) * gleam +
        glow;
    shine.add(
      xs[i],
      ys[i],
      Color.lerp(
        tint,
        Colors.white,
        0.6,
      )!.withValues(alpha: strength.clamp(0.0, 1.0)),
    );
  }

  // Solo las caras que miran a la cámara, de atrás hacia adelante.
  final starHidden = cos(spin) * cos(lean) < 0.12;
  final visible = <(double, (int, int, int))>[];
  for (final face in _mesh.faces) {
    final (a, b, c) = face;
    final area =
        (xs[b] - xs[a]) * (ys[c] - ys[a]) - (ys[b] - ys[a]) * (xs[c] - xs[a]);
    final star = _mesh.vertices[a].part == _Part.star;
    if (star ? starHidden : area <= 0) continue;
    visible.add((zs[a] + zs[b] + zs[c] + (star ? 0.12 : 0), face));
  }
  visible.sort((a, b) => a.$1.compareTo(b.$1));
  for (final (_, (a, b, c)) in visible) {
    base.triangle(a, b, c);
    shine.triangle(a, b, c);
  }
  base.draw(canvas);
  shine.draw(canvas, add: true);
}
