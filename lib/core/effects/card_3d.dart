import 'dart:math';

import 'package:flutter/material.dart';

import '../widgets/card_back.dart';

/// Muestra [child], la cara de una carta, como un objeto 3D: con perspectiva,
/// canto con grosor, luz según la inclinación y el reverso al darse vuelta.
///
/// [child] debe medir [width] por [height]. Los giros van en radianes: con
/// [tiltX] positivo el borde de abajo se acerca al que mira y con [tiltY]
/// positivo se acerca el borde izquierdo. [depth] es cuánto se levanta de la
/// mesa, en píxeles.
class Card3D extends StatelessWidget {
  /// Crea la carta.
  const Card3D({
    super.key,
    required this.width,
    required this.height,
    required this.child,
    this.tiltX = 0,
    this.tiltY = 0,
    this.angle = 0,
    this.depth = 0,
    this.scale = 1,
    this.edgeColor = const Color(0xFFEDEAE0),
  });

  /// Ancho de la carta sin escalar.
  final double width;

  /// Alto de la carta sin escalar.
  final double height;

  /// Cara de la carta.
  final Widget child;

  /// Giro sobre el eje horizontal.
  final double tiltX;

  /// Giro sobre el eje vertical.
  final double tiltY;

  /// Giro plano, como una manecilla.
  final double angle;

  /// Cuánto se acerca al que mira.
  final double depth;

  /// Tamaño respecto del original.
  final double scale;

  /// Color del canto.
  final Color edgeColor;

  /// Si está completamente apoyada, sin nada que mostrar en 3D.
  bool get _flat =>
      tiltX == 0 && tiltY == 0 && angle == 0 && depth == 0 && scale == 1;

  @override
  Widget build(BuildContext context) {
    // La cámara queda a unas cinco cartas de distancia.
    final camera = height * 5;
    final turn = Matrix4.identity()
      ..rotateZ(angle)
      ..rotateX(tiltX)
      ..rotateY(tiltY)
      ..scaleByDouble(scale, scale, scale, 1);
    final view = Matrix4.identity()
      ..setEntry(3, 2, -1 / camera)
      ..translateByDouble(0, 0, min(depth, camera * 0.6), 1)
      ..multiply(turn);
    final thickness = height * 0.028;
    final front = cos(tiltX) * cos(tiltY) >= 0;
    final face = _flat
        ? view
        : (view.clone()
            ..translateByDouble(0, 0, thickness / 2 * (front ? 1 : -1), 1)
            ..rotateY(front ? 0 : pi));
    // De canto se oscurece y de frente se ilumina.
    final facing = (cos(tiltX) * cos(tiltY)).abs();
    final shade = (0.5 * (1 - facing)).clamp(0.0, 0.5);
    final radius = BorderRadius.circular(height * 0.04);
    final gleam = sin(tiltX) * 1.2 - sin(tiltY) * 1.2;
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        fit: StackFit.expand,
        children: [
          if (!_flat)
            CustomPaint(
              painter: _EdgePainter(
                view: view,
                turn: turn,
                depth: min(depth, camera * 0.6),
                camera: camera,
                thickness: thickness,
                radius: height * 0.04,
                color: edgeColor,
              ),
            ),
          Transform(
            alignment: Alignment.center,
            transform: face,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // La cara sigue en el árbol aunque se vea el reverso, para no
                // volver a cargar su imagen en cada vuelta.
                Visibility.maintain(visible: front, child: child),
                if (!front)
                  ClipRRect(
                    borderRadius: radius,
                    child: Image.asset(cardBackAsset, fit: BoxFit.cover),
                  ),
                if (!_flat)
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: radius,
                        color: Colors.black.withValues(alpha: shade),
                        gradient: gleam.abs() < 0.02
                            ? null
                            : LinearGradient(
                                begin: Alignment(-1 + gleam, -1),
                                end: Alignment(1 + gleam, 1),
                                colors: [
                                  Colors.black.withValues(alpha: shade),
                                  Colors.white.withValues(
                                    alpha: 0.28 * (1 - shade),
                                  ),
                                  Colors.black.withValues(alpha: shade),
                                ],
                                stops: const [0.3, 0.5, 0.7],
                              ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// El canto de la carta: una franja que recorre su contorno.
class _EdgePainter extends CustomPainter {
  _EdgePainter({
    required this.view,
    required this.turn,
    required this.depth,
    required this.camera,
    required this.thickness,
    required this.radius,
    required this.color,
  });

  final Matrix4 view;
  final Matrix4 turn;
  final double depth;
  final double camera;
  final double thickness;
  final double radius;
  final Color color;

  /// Punto del modelo ya proyectado, desde el centro.
  Offset _project(double x, double y, double z) {
    final m = view.storage;
    final w = m[3] * x + m[7] * y + m[11] * z + m[15];
    return Offset(
      (m[0] * x + m[4] * y + m[8] * z + m[12]) / w,
      (m[1] * x + m[5] * y + m[9] * z + m[13]) / w,
    );
  }

  /// Dirección o punto girado, sin perspectiva.
  (double, double, double) _rotate(double x, double y) {
    final m = turn.storage;
    return (
      m[0] * x + m[4] * y,
      m[1] * x + m[5] * y,
      m[2] * x + m[6] * y,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    final outline = <Offset>[];
    for (final (sx, sy, quarter) in const [
      (1, 1, 0),
      (-1, 1, 1),
      (-1, -1, 2),
      (1, -1, 3),
    ]) {
      for (var i = 0; i <= 4; i++) {
        final t = (quarter + i / 4) * pi / 2;
        outline.add(
          Offset(
            sx * (size.width / 2 - radius) + cos(t) * radius,
            sy * (size.height / 2 - radius) + sin(t) * radius,
          ),
        );
      }
    }
    final half = thickness / 2;
    for (var i = 0; i < outline.length; i++) {
      final a = outline[i];
      final b = outline[(i + 1) % outline.length];
      final side = b - a;
      final length = side.distance;
      if (length == 0) continue;
      final (nx, ny, nz) = _rotate(side.dy / length, -side.dx / length);
      final (px, py, pz) = _rotate((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
      // Solo los trozos que miran a la cámara.
      final toCamera = -nx * px - ny * py + nz * (camera - depth - pz);
      if (toCamera <= 0) continue;
      final light = (0.66 - 0.3 * ny + 0.1 * nz).clamp(0.35, 1.0);
      final points = [
        _project(a.dx, a.dy, half),
        _project(b.dx, b.dy, half),
        _project(b.dx, b.dy, -half),
        _project(a.dx, a.dy, -half),
      ];
      canvas.drawPath(
        Path()..addPolygon(points, true),
        Paint()..color = Color.lerp(Colors.black, color, light)!,
      );
    }
  }

  @override
  bool shouldRepaint(_EdgePainter old) =>
      old.view != view || old.color != color || old.thickness != thickness;
}
