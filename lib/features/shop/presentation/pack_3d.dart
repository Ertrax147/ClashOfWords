import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_motion.dart';

// Sobre en 3D: una malla de triángulos inflada, con frente, reverso, sellos y
// una tira que se rasga y se enrolla. Todo se calcula aquí (giro, cámara y luz
// por vértice) y se dibuja con `Canvas.drawVertices`, sin motor 3D ni
// dependencias. El ancho del sobre mide 1 y el eje Y apunta hacia arriba.

/// Proporción ancho/alto del sobre (`assets/packs/pack-front.jpg`).
const packAspect = 800 / 1433;

const _frontAsset = 'assets/packs/pack-front.jpg';
const _backAsset = 'assets/packs/pack-back.jpg';

/// Alto del sobre y altura de su borde de arriba.
const _tall = 1433 / 800;
const _top = _tall / 2;

/// Dónde termina la tira de arriba y dónde empieza el sello de abajo, como
/// fracción del alto.
const _seam = 59 / 1075;
const _bottomSeal = 0.945;

/// Altura de la línea de corte.
const _seamY = _top - _seam * _tall;

/// Cuánto se infla cada cara.
const _puff = 0.15;

/// Distancia de la cámara.
const _camera = 4.6;

/// Columnas y filas de la malla del cuerpo, y filas de la tira.
const _columns = 44;
const _bodyRows = 30;
const _stripRows = 5;

/// Mitad del ancho del sobre a distintas alturas, sacada de la silueta de la
/// imagen (de arriba a abajo).
const _halfWidths = <double>[
  0.4881, 0.4938, 0.4938, 0.4913, 0.4838, 0.475, 0.4675, 0.4612, //
  0.4556, 0.45, 0.4475, 0.4475, 0.4475, 0.4475, 0.4475, 0.4475, //
  0.4475, 0.4475, 0.4475, 0.4475, 0.4475, 0.4475, 0.4475, 0.4475, //
  0.4475, 0.4475, 0.4475, 0.4475, 0.4475, 0.4475, 0.4475, 0.4475, //
  0.45, 0.455, 0.4637, 0.4713, 0.48, 0.4881, 0.4938, 0.4938, //
  0.4875, //
];

double _halfWidth(double v) {
  final k = v.clamp(0.0, 1.0) * (_halfWidths.length - 1);
  final i = min(_halfWidths.length - 2, k.floor());
  return _halfWidths[i] + (_halfWidths[i + 1] - _halfWidths[i]) * (k - i);
}

double _unit(double x) => x.clamp(0.0, 1.0);
double _power(double base, double exponent) => pow(base, exponent).toDouble();

/// Campana de Gauss centrada en 0.
double _bell(double x) => exp(-x * x);
double _easeOut(double t) => Curves.easeOutCubic.transform(_unit(t));

/// Posición horizontal de cada columna, de -1 a 1, más juntas en los bordes.
final _columnX = List<double>.generate(_columns + 1, (i) {
  final t = i / _columns * 2 - 1;
  return sin(t * pi / 2) * 0.6 + t * 0.4;
});

/// Dientes del corte: el cuerpo y la tira comparten el mismo borde, así que
/// no se nota hasta que se separan.
final _teeth = List<double>.generate(
  _columns + 1,
  (i) =>
      (sin(i * 2.7) * 0.5 + sin(i * 5.1 + 1.3) * 0.35 + (i.isOdd ? 0.35 : -0.35)) *
      0.0042,
);

int _argb(double a, double r, double g, double b) =>
    ((_unit(a) * 255).round() << 24) |
    ((_unit(r) * 255).round() << 16) |
    ((_unit(g) * 255).round() << 8) |
    (_unit(b) * 255).round();

/// Color de una luz que se suma a lo que hay debajo: la fuerza va en el alfa.
int _lightArgb(double r, double g, double b) {
  final strength = max(r, max(g, b));
  if (strength <= 0.003) return 0x00FFFFFF;
  return _argb(strength, r / strength, g / strength, b / strength);
}

/// Una cuadrícula de vértices con todo lo que se necesita para dibujarla.
class _Grid {
  _Grid(this.columns, this.rows)
    : count = (columns + 1) * (rows + 1),
      rest = Float32List((columns + 1) * (rows + 1) * 3),
      view = Float32List((columns + 1) * (rows + 1) * 3),
      normal = Float32List((columns + 1) * (rows + 1) * 3),
      screen = Float32List((columns + 1) * (rows + 1) * 2),
      uv = Float32List((columns + 1) * (rows + 1) * 2),
      base = Int32List((columns + 1) * (rows + 1)),
      shine = Int32List((columns + 1) * (rows + 1)),
      inner = Int32List((columns + 1) * (rows + 1));

  final int columns;
  final int rows;
  final int count;

  /// Posición del modelo, posición ya girada y normal.
  final Float32List rest;
  final Float32List view;
  final Float32List normal;

  /// Posición en pantalla y en la textura (de 0 a 1).
  final Float32List screen;
  final Float32List uv;

  /// Color por la luz, brillo que se suma y color del interior.
  final Int32List base;
  final Int32List shine;
  final Int32List inner;
}

/// Trocito de papel metálico que salta al rasgar.
class _Fleck {
  _Fleck(this.x, this.y, this.z, this.vx, this.vy, this.vz, Random random)
    : angle = random.nextDouble() * 6,
      size = 0.008 + random.nextDouble() * 0.014,
      spin = (random.nextDouble() - 0.5) * 16,
      warm = random.nextBool();

  double x;
  double y;
  double z;
  double vx;
  double vy;
  double vz;
  double angle;
  double life = 1;
  final double size;
  final double spin;
  final bool warm;
}

/// Qué está haciendo el dedo.
enum _Grab { none, turn, tear }

/// Estado y geometría del sobre. La comparten la capa de atrás (interior y
/// luz) y la de adelante (caras y tira), porque las cartas van entre las dos.
class _PackScene extends ChangeNotifier {
  final _front = _Grid(_columns, _bodyRows);
  final _back = _Grid(_columns, _bodyRows);
  final _strip = _Grid(_columns, _stripRows);
  final _random = Random();
  final List<_Fleck> _flecks = [];

  ui.ImageShader? frontShader;
  ui.ImageShader? backShader;
  Size frontSize = Size.zero;
  Size backSize = Size.zero;

  Color glow = Colors.white;
  bool calm = false;
  double yaw = -0.35;
  double pitch = 0.12;
  double yawSpeed = 0;

  /// Cuánto se rasgó, de 0 a 1, y desde qué lado.
  double tip = 0;
  bool fromRight = false;

  /// Segundos desde que la tira se soltó, o `null` si sigue cerrado.
  double? released;

  /// Se termina de rasgar solo, o se vuelve a cerrar.
  bool finishing = false;
  bool closing = false;
  bool touched = false;
  _Grab grab = _Grab.none;
  double flash = 0;
  double clock = 0;

  bool _dirty = true;
  double _unitPx = 0;
  Offset _center = Offset.zero;
  double _shapeTip = -1;
  double _shapeOpen = -1;
  bool _shapeRight = false;
  List<int> _frontOut = const [];
  List<int> _frontIn = const [];
  List<int> _backOut = const [];
  List<int> _backIn = const [];

  void changed() {
    _dirty = true;
    notifyListeners();
  }

  /// Punto de la línea de corte donde va el rasgado.
  double get tipX => (fromRight ? 1 - tip * 2 : tip * 2 - 1) * _halfWidth(_seam);

  void nearestTurn() => yaw -= (yaw / (2 * pi)).round() * 2 * pi;

  /// Adelanta el rasgado y suelta trocitos cada cierto avance. Devuelve si
  /// pasó por uno de esos puntos.
  bool ripTo(double value) {
    final before = (tip * 24).floor();
    tip = max(tip, _unit(value));
    if ((tip * 24).floor() == before) return false;
    _spray(3, tipX, 0.03, 0.9, 1.1);
    return true;
  }

  void release() {
    tip = 1;
    released = 0;
    finishing = false;
    closing = false;
    grab = _Grab.none;
    flash = 1;
    nearestTurn();
    _spray(60, 0, 0.9, 1.7, 2.3);
  }

  void _spray(int count, double x, double spread, double speed, double up) {
    if (calm) return;
    double side() => _random.nextDouble() - 0.5;
    for (var i = 0; i < count; i++) {
      _flecks.add(
        _Fleck(
          x + side() * spread,
          _seamY,
          side() * 0.1,
          side() * speed,
          _random.nextDouble() * up + 0.4,
          (_random.nextDouble() - 0.2) * speed,
          _random,
        ),
      );
    }
  }

  /// Avanza [dt] segundos.
  void step(double dt) {
    clock += dt;
    flash = max(0.0, flash - dt * 3.2);
    if (closing) {
      tip = max(0.0, tip - dt * 3);
      if (tip == 0) closing = false;
    }
    final out = released != null;
    if (out || finishing || grab == _Grab.tear) {
      // Al rasgar se pone de frente y un poco inclinado, para ver la boca.
      final ease = 1 - exp(-dt * 9);
      final goal = out ? 0.0 : (fromRight ? -1 : 1) * (tip - 0.5) * 0.4;
      yaw += (goal - yaw) * ease;
      pitch += ((out ? 0.3 : 0.26) - pitch) * ease;
    } else if (!touched) {
      if (!calm) yaw = -0.35 * cos(clock * 0.9);
    } else if (grab == _Grab.none) {
      yaw += yawSpeed * dt;
      yawSpeed *= exp(-dt * 2.5);
    }
    if (out) released = released! + dt;
    for (final p in _flecks) {
      p.life -= dt * 0.95;
      p.vy -= 2.8 * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.z += p.vz * dt;
      p.angle += p.spin * dt;
    }
    _flecks.removeWhere((p) => p.life <= 0);
    changed();
  }

  // --- Proyección ---------------------------------------------------------

  /// Gira un punto del modelo y lo lleva a la pantalla.
  Offset project(double x, double y, double z) {
    final x1 = x * cos(yaw) + z * sin(yaw);
    final z1 = -x * sin(yaw) + z * cos(yaw);
    final y1 = y * cos(pitch) - z1 * sin(pitch);
    final z2 = y * sin(pitch) + z1 * cos(pitch);
    final f = _camera / (_camera - z2) * _unitPx;
    return Offset(_center.dx + x1 * f, _center.dy - y1 * f);
  }

  /// Gira, proyecta y calcula las normales de [g]; [side] es 1 si mira hacia
  /// adelante y -1 si mira hacia atrás.
  void _transform(_Grid g, double side) {
    final cy = cos(yaw);
    final sy = sin(yaw);
    final cp = cos(pitch);
    final sp = sin(pitch);
    final p = g.rest;
    final q = g.view;
    for (var k = 0; k < g.count; k++) {
      final x = p[k * 3];
      final y = p[k * 3 + 1];
      final z = p[k * 3 + 2];
      final x1 = x * cy + z * sy;
      final z1 = -x * sy + z * cy;
      final y1 = y * cp - z1 * sp;
      final z2 = y * sp + z1 * cp;
      final f = _camera / (_camera - z2) * _unitPx;
      q[k * 3] = x1;
      q[k * 3 + 1] = y1;
      q[k * 3 + 2] = z2;
      g.screen[k * 2] = _center.dx + x1 * f;
      g.screen[k * 2 + 1] = _center.dy - y1 * f;
    }
    final row = g.columns + 1;
    for (var j = 0; j <= g.rows; j++) {
      for (var i = 0; i <= g.columns; i++) {
        final k = j * row + i;
        final l = (i > 0 ? k - 1 : k) * 3;
        final r = (i < g.columns ? k + 1 : k) * 3;
        final u = (j > 0 ? k - row : k) * 3;
        final d = (j < g.rows ? k + row : k) * 3;
        final ax = q[r] - q[l];
        final ay = q[r + 1] - q[l + 1];
        final az = q[r + 2] - q[l + 2];
        final bx = q[u] - q[d];
        final by = q[u + 1] - q[d + 1];
        final bz = q[u + 2] - q[d + 2];
        final nx = ay * bz - az * by;
        final ny = az * bx - ax * bz;
        final nz = ax * by - ay * bx;
        final length = sqrt(nx * nx + ny * ny + nz * nz);
        final scale = length == 0 ? 0.0 : side / length;
        g.normal[k * 3] = nx * scale;
        g.normal[k * 3 + 1] = ny * scale;
        g.normal[k * 3 + 2] = nz * scale;
      }
    }
  }

  /// Ilumina el vértice [k]: luz difusa más los reflejos del papel metálico.
  /// [spill] es la luz del interior que baña el borde.
  void _shade(_Grid g, int k, {double flip = 1, double spill = 0}) {
    final nx = g.normal[k * 3] * flip;
    final ny = g.normal[k * 3 + 1] * flip;
    final nz = g.normal[k * 3 + 2] * flip;
    final diffuse = max(0.0, -0.33 * nx + 0.52 * ny + 0.79 * nz);
    final half = max(0.0, -0.175 * nx + 0.275 * ny + 0.945 * nz);
    // Dirección del reflejo: dos luces a los lados y una arriba.
    final rx = 2 * nz * nx;
    final ry = 2 * nz * ny;
    final gleam =
        _power(half, 42) * 0.42 +
        _bell((rx + 0.62) / 0.13) * 0.34 +
        _bell((rx - 0.78) / 0.09) * 0.2 +
        _bell((ry - 0.72) / 0.12) * 0.26;
    final edge = 1 - min(1.0, nz.abs());
    final rim = edge * edge * edge * 0.22;
    // Un poco de arcoíris, como el foil.
    final hue = rx * 5 + ry * 4;
    final foil = 0.09 * (gleam + 0.25);
    final light = min(1.0, 0.4 + 0.72 * diffuse);
    g.base[k] = _argb(1, light, light, light);
    g.shine[k] = _lightArgb(
      gleam + rim * 0.5 + foil * sin(hue) + glow.r * spill,
      gleam + rim + foil * sin(hue + 2.1) + glow.g * spill,
      gleam + rim + foil * sin(hue + 4.2) + glow.b * spill,
    );
  }

  // --- Formas -------------------------------------------------------------

  /// Cuánto pasó el rasgado más allá de la columna [i], de 0 a 1, con un
  /// borde suave de ancho [soft].
  double _passed(int i, double soft) {
    final u = (_columnX[i] + 1) / 2;
    return _unit((fromRight ? u - (1 - tip) : tip - u) / soft);
  }

  /// Da forma al cuerpo: dos caras infladas y unidas por los bordes, con
  /// arrugas junto a los sellos. Donde ya se rasgó, la boca se abre.
  void _shapeBody() {
    final open = released == null ? 0.0 : _easeOut(released! / 0.35);
    if (tip == _shapeTip && open == _shapeOpen && fromRight == _shapeRight) {
      return;
    }
    _shapeTip = tip;
    _shapeOpen = open;
    _shapeRight = fromRight;
    for (final (g, side) in [(_front, 1), (_back, -1)]) {
      var k = 0;
      for (var j = 0; j <= _bodyRows; j++) {
        for (var i = 0; i <= _columns; i++, k++) {
          final u = _columnX[i];
          final v0 = _seam + _teeth[i];
          final v = v0 + (1 - v0) * _power(j / _bodyRows, 1.2);
          final x = u * _halfWidth(v);
          final below = max(0.0, v - _seam);
          final above = _bottomSeal - v;
          final edge = _power(max(0.0, 1 - _power(u.abs(), 2.6)), 0.62);
          final a = _unit(below / 0.17);
          final b = _unit(above / 0.17);
          var puff =
              _power(sin(a * pi / 2), 0.8) * _power(sin(b * pi / 2), 0.8);
          final passed = _passed(i, 0.3);
          final gap = passed * passed * (3 - 2 * passed) * (0.42 + 0.58 * open);
          if (b > 0) puff += (1 - puff) * 0.8 * gap * exp(-below / 0.12);
          final wrinkle =
              0.011 *
                  sin(u * 19 + 2 * sin(u * 7 + (side < 0 ? 1 : 0))) *
                  (_bell(below / 0.1) * min(1.0, below / 0.02) +
                      _bell(above / 0.1) * _unit(above / 0.02)) +
              0.004 * sin(v * 46 + u * 6) * u * u * u * u * a * b;
          final ridge = above < 0 ? 0.004 * sin(-above * pi * 2 / 0.0125) : 0.0;
          g.rest[k * 3] = x;
          g.rest[k * 3 + 1] = _top - v * _tall;
          g.rest[k * 3 + 2] =
              side * (_puff * edge * puff + wrinkle * edge + 0.0015) + ridge;
          g.uv[k * 2] = 0.5 + side * x;
          g.uv[k * 2 + 1] = v;
        }
      }
    }
  }

  /// Da forma a la tira: lo ya rasgado se enrolla en un cilindro inclinado
  /// desde el punto de corte. Suelta, vuela girando.
  void _shapeStrip() {
    const radius = 0.07;
    const bendMax = 2.15;
    const fold = 0.3;
    final cf = cos(fold);
    final sf = sin(fold);
    final dir = fromRight ? -1.0 : 1.0;
    final origin = tipX * 1.001;
    final t = released ?? 0.0;
    var k = 0;
    for (var j = 0; j <= _stripRows; j++) {
      for (var i = 0; i <= _columns; i++, k++) {
        final v = (_seam + _teeth[i]) * j / _stripRows;
        final along = _columnX[i] * _halfWidth(v);
        var x = along - origin;
        var y = _top - v * _tall - _seamY;
        var z = 0.004 * sin(j * 2.6);
        final d = tip > 0 ? -dir * x * cf - y * sf : 0.0;
        if (d > 0) {
          final bend = min(d / radius, bendMax);
          final rest = max(0.0, d - radius * bendMax);
          final flat = radius * sin(bend) + rest * cos(bendMax);
          x -= dir * cf * (flat - d);
          y -= sf * (flat - d);
          z += radius * (1 - cos(bend)) + rest * sin(bendMax);
        }
        if (t > 0) {
          final px = dir * 0.05;
          final turn = -dir * t * 5.5;
          final roll = t * 4;
          final x0 = x - px;
          final y0 = y - 0.14;
          final z0 = z - 0.2;
          final x1 = x0 * cos(turn) - y0 * sin(turn);
          final y1 = x0 * sin(turn) + y0 * cos(turn);
          x = x1 + px + dir * t * 1.1;
          y = y1 * cos(roll) - z0 * sin(roll) + 0.14 + t * 1.5 - t * t * 2.2;
          z = y1 * sin(roll) + z0 * cos(roll) + 0.2 + t * 0.9;
        }
        _strip.rest[k * 3] = x + origin;
        _strip.rest[k * 3 + 1] = y + _seamY;
        _strip.rest[k * 3 + 2] = z;
        _strip.uv[k * 2] = 0.5 + along;
        _strip.uv[k * 2 + 1] = v;
      }
    }
  }

  /// Separa los triángulos de una cara del cuerpo entre los que muestran el
  /// lado de afuera y los que muestran el interior.
  (List<int>, List<int>) _sortFaces(_Grid g, double side) {
    final outer = <int>[];
    final inner = <int>[];
    final s = g.screen;
    void add(int a, int b, int c) {
      final area =
          (s[b * 2] - s[a * 2]) * (s[c * 2 + 1] - s[a * 2 + 1]) -
          (s[b * 2 + 1] - s[a * 2 + 1]) * (s[c * 2] - s[a * 2]);
      (area * side > 0 ? outer : inner)
        ..add(a)
        ..add(b)
        ..add(c);
    }

    final row = g.columns + 1;
    for (var j = 0; j < g.rows; j++) {
      for (var i = 0; i < g.columns; i++) {
        final a = j * row + i;
        add(a, a + 1, a + row);
        add(a + 1, a + row + 1, a + row);
      }
    }
    return (outer, inner);
  }

  /// Fija el centro y la escala: hace falta antes de proyectar.
  void layout(Size size, double height) {
    final center = size.center(Offset.zero);
    final unit = height / _tall;
    if (center == _center && unit == _unitPx) return;
    _center = center;
    _unitPx = unit;
    _dirty = true;
  }

  /// Recalcula la malla, una sola vez por cuadro.
  void _prepare() {
    if (!_dirty) return;
    _dirty = false;
    _shapeBody();
    _shapeStrip();
    _transform(_front, 1);
    _transform(_back, -1);
    _transform(_strip, 1);
    for (final g in [_front, _back]) {
      for (var k = 0; k < g.count; k++) {
        final i = k % (_columns + 1);
        final below = g.uv[k * 2 + 1] - _seam;
        final lit = tip > 0 ? _passed(i, 0.15) : 0.0;
        _shade(g, k, spill: lit * exp(-below / 0.035) * 0.55);
        if (tip > 0) {
          // Interior plateado, iluminado cerca de la boca.
          final near = exp(-below / 0.16) * lit;
          final silver = 0.3 + 0.4 * g.normal[k * 3 + 2].abs();
          g.inner[k] = _argb(
            1,
            silver * 0.8 + glow.r * near * 0.7,
            silver * 0.95 + glow.g * near * 0.7,
            silver + glow.b * near * 0.7,
          );
        }
      }
    }
    for (var k = 0; k < _strip.count; k++) {
      _shade(_strip, k, flip: _strip.normal[k * 3 + 2] < 0 ? -1 : 1);
    }
    final (frontOut, frontIn) = _sortFaces(_front, 1);
    final (backOut, backIn) = _sortFaces(_back, -1);
    _frontOut = frontOut;
    _frontIn = frontIn;
    _backOut = backOut;
    _backIn = backIn;
  }

  // --- Dibujo -------------------------------------------------------------

  void _draw(
    Canvas canvas,
    Float32List positions,
    Int32List colors,
    List<int> indices, {
    ui.Shader? shader,
    Float32List? texture,
    bool add = false,
  }) {
    if (indices.isEmpty) return;
    final vertices = ui.Vertices.raw(
      ui.VertexMode.triangles,
      positions,
      colors: colors,
      textureCoordinates: shader == null ? null : texture,
      indices: Uint16List.fromList(indices),
    );
    final paint = Paint()..color = const Color(0xFFFFFFFF);
    if (shader != null) paint.shader = shader;
    if (add) paint.blendMode = BlendMode.plus;
    canvas.drawVertices(vertices, BlendMode.modulate, paint);
    vertices.dispose();
  }

  void _drawFaces(Canvas canvas, _Grid g, List<int> faces, {bool back = false}) {
    final shader = back ? backShader : frontShader;
    if (shader == null) return;
    final size = back ? backSize : frontSize;
    // Las coordenadas de textura van en píxeles de la imagen.
    final texture = Float32List(g.count * 2);
    for (var k = 0; k < g.count; k++) {
      texture[k * 2] = g.uv[k * 2] * size.width;
      texture[k * 2 + 1] = g.uv[k * 2 + 1] * size.height;
    }
    _draw(canvas, g.screen, g.base, faces, shader: shader, texture: texture);
    _draw(canvas, g.screen, g.shine, faces, add: true);
  }

  void _drawStrip(Canvas canvas) {
    final t = released ?? 0.0;
    if (t > 1) return;
    final s = _strip.screen;
    final q = _strip.view;
    const row = _columns + 1;
    // Enrollada se tapa a sí misma: se dibuja de atrás hacia adelante.
    final quads = [
      for (var j = 0; j < _stripRows; j++)
        for (var i = 0; i < _columns; i++) j * row + i,
    ];
    double depth(int a) => q[a * 3 + 2] + q[(a + row + 1) * 3 + 2];
    quads.sort((a, b) => depth(a).compareTo(depth(b)));
    final faded = t > 0.75;
    if (faded) {
      canvas.saveLayer(
        null,
        Paint()..color = Color.fromRGBO(0, 0, 0, _unit((1 - t) * 4)),
      );
    }
    final run = <int>[];
    var showsFront = true;
    void flush() {
      if (run.isEmpty) return;
      _drawFaces(canvas, _strip, run, back: !showsFront);
      run.clear();
    }

    for (final a in quads) {
      final d = a + row;
      final area =
          (s[a * 2 + 2] - s[a * 2]) * (s[d * 2 + 1] - s[a * 2 + 1]) -
          (s[a * 2 + 3] - s[a * 2 + 1]) * (s[d * 2] - s[a * 2]);
      if ((area > 0) != showsFront) {
        flush();
        showsFront = area > 0;
      }
      run.addAll([a, a + 1, d, a + 1, d + 1, d]);
    }
    flush();
    if (faded) canvas.restore();
  }

  /// Disco de luz que se apaga hacia el borde.
  void _halo(Canvas canvas, Offset at, double radius, Color color, double a) {
    if (a <= 0 || radius <= 0) return;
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

  /// Rayos que salen por la boca del sobre.
  void _drawBeams(Canvas canvas) {
    if (tip <= 0) return;
    final open = released == null ? 0.0 : _easeOut(released! / 0.3);
    final length = 0.16 + 0.3 * tip + 0.5 * open;
    const levels = [(-0.06, 1.0), (0.35, 0.42), (1.0, 0.0)];
    final positions = Float32List((_columns + 1) * 6);
    final colors = Int32List((_columns + 1) * 3);
    final indices = <int>[];
    for (var i = 0; i <= _columns; i++) {
      final x = _front.rest[i * 3];
      final wave =
          0.72 + 0.28 * sin(i * 1.9 + clock * 3) * sin(i * 0.7 - clock * 2);
      final strength = _passed(i, 0.1) * wave * (0.75 + 0.25 * open);
      for (final (n, (at, fade)) in levels.indexed) {
        final k = i * 3 + n;
        final p = project(
          x * (1 + max(0.0, at) * 0.3),
          _seamY + at * length * wave,
          0,
        );
        positions[k * 2] = p.dx;
        positions[k * 2 + 1] = p.dy;
        final white = fade * 0.45;
        colors[k] = _argb(
          strength * fade,
          glow.r + (1 - glow.r) * white,
          glow.g + (1 - glow.g) * white,
          glow.b + (1 - glow.b) * white,
        );
      }
      if (i > 0) {
        final k = i * 3;
        for (final n in const [0, 1]) {
          indices.addAll([
            k - 3 + n, k + n, k - 2 + n, //
            k + n, k + 1 + n, k - 2 + n,
          ]);
        }
      }
    }
    _draw(canvas, positions, colors, indices, add: true);
  }

  void _drawFlecks(Canvas canvas) {
    if (_flecks.isEmpty) return;
    final positions = Float32List(_flecks.length * 8);
    final colors = Int32List(_flecks.length * 4);
    final indices = <int>[];
    for (final (n, p) in _flecks.indexed) {
      final turn = cos(p.angle * 1.7);
      final light = 0.55 + 0.45 * turn.abs();
      for (final (m, (u, v)) in const [(-1, -1), (1, -1), (1, 1), (-1, 1)]
          .indexed) {
        final at = project(
          p.x + (u * cos(p.angle) - v * turn * sin(p.angle)) * p.size,
          p.y + (u * sin(p.angle) + v * turn * cos(p.angle)) * p.size,
          p.z + v * sin(p.angle * 1.7) * p.size,
        );
        final k = n * 4 + m;
        positions[k * 2] = at.dx;
        positions[k * 2 + 1] = at.dy;
        colors[k] = p.warm
            ? _argb(p.life * 2, light, light * 0.82, light * 0.4)
            : _argb(p.life * 2, light * 0.75, light * 0.97, light);
      }
      final k = n * 4;
      indices.addAll([k, k + 1, k + 2, k, k + 2, k + 3]);
    }
    _draw(canvas, positions, colors, indices);
  }

  /// Lo que va detrás de las cartas: sombra, interior y rayos.
  void paintBehind(Canvas canvas) {
    _prepare();
    final floor = _center + Offset(0, _unitPx * 1.02);
    canvas.drawOval(
      Rect.fromCenter(
        center: floor,
        width: _unitPx * (0.6 + 0.5 * cos(yaw).abs()),
        height: _unitPx * 0.07,
      ),
      Paint()
        ..color = const Color(0x80000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );
    if (tip <= 0) return;
    _draw(canvas, _front.screen, _front.inner, _frontIn);
    _draw(canvas, _back.screen, _back.inner, _backIn);
    _drawBeams(canvas);
  }

  /// Lo que va delante de las cartas: las caras de afuera y la tira.
  void paintFront(Canvas canvas) {
    _prepare();
    final facing = cos(yaw) > 0;
    if (!facing) _drawStrip(canvas);
    _drawFaces(canvas, _back, _backOut, back: true);
    _drawFaces(canvas, _front, _frontOut);
    if (facing) _drawStrip(canvas);
    if (released == null) {
      if (tip > 0.005) {
        // Destello donde va el dedo.
        final at = project(tipX, _seamY, 0.02);
        final flicker = 0.8 + 0.2 * sin(clock * 40);
        _halo(canvas, at, _unitPx * 0.17, glow, 0.75 * flicker);
        _halo(canvas, at, _unitPx * 0.05, Colors.white, 1);
      } else if (facing && !calm && !touched) {
        // Pista: una luz corre por la tira invitando a rasgarla.
        final t = (clock * 0.55) % 1.7;
        if (t < 1) {
          _halo(
            canvas,
            project((t * 2 - 1) * 0.45, _top - _seam * _tall * 0.5, 0.02),
            _unitPx * 0.1,
            const Color(0xFFCCFFFF),
            0.7 * sin(t * pi),
          );
        }
      }
    }
    _drawFlecks(canvas);
    if (!calm) {
      _halo(
        canvas,
        project(0, _seamY, 0),
        _unitPx * 1.6,
        const Color(0xFFFFEDC4),
        flash * 0.55,
      );
    }
  }

  @override
  void dispose() {
    frontShader?.dispose();
    backShader?.dispose();
    super.dispose();
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.scene, this.height, {required this.behind})
    : super(repaint: scene);

  final _PackScene scene;
  final double height;
  final bool behind;

  @override
  void paint(Canvas canvas, Size size) {
    scene.layout(size, height);
    if (behind) {
      scene.paintBehind(canvas);
    } else {
      scene.paintFront(canvas);
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.scene != scene || old.height != height || old.behind != behind;
}

/// Sobre 3D que el alumno rasga deslizando el dedo por la tira de arriba y
/// que gira al arrastrarlo desde cualquier otra parte.
///
/// Ocupa todo el espacio que le den, con el sobre al centro. Si suelta antes
/// del 40 % se vuelve a cerrar; después se termina de abrir solo. Al soltarse
/// la tira llama a [onTorn] una sola vez, y desde ahí el sobre cae según
/// [flight].
class TearablePack extends StatefulWidget {
  /// Crea el sobre.
  const TearablePack({
    super.key,
    required this.height,
    required this.glow,
    required this.flight,
    required this.onTorn,
    this.tearNow = false,
    this.contents,
  });

  /// Alto del sobre; el ancho sale de [packAspect].
  final double height;

  /// Color de la luz que sale: el de la mejor carta.
  final Color glow;

  /// Avance de la salida de las cartas, de 0 a 1: marca cuándo cae el sobre.
  final Animation<double> flight;

  /// La tira se soltó.
  final VoidCallback onTorn;

  /// Si es verdadero, el sobre se abre solo (por ejemplo con un botón).
  final bool tearNow;

  /// Las cartas: van dentro del sobre, entre el interior y el frente.
  final Widget? contents;

  @override
  State<TearablePack> createState() => _TearablePackState();
}

class _TearablePackState extends State<TearablePack>
    with SingleTickerProviderStateMixin {
  final _scene = _PackScene();
  late final Ticker _ticker;
  final List<(ImageStream, ImageStreamListener)> _streams = [];
  Duration _last = Duration.zero;
  bool _torn = false;

  /// Segundos sin tocar el sobre: pasado un rato deja de moverse, para no
  /// mantener la pantalla ocupada para siempre.
  double _idle = 0;
  static const _idleLimit = 80.0;

  Size _size = Size.zero;
  double _startAt = 0;
  double _startTip = 0;
  bool _moved = false;

  double get _unitPx => widget.height / _tall;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scene.calm = AppMotion.reduced(context);
    if (_streams.isEmpty) {
      _load(_frontAsset, (shader, size) {
        _scene.frontShader?.dispose();
        _scene
          ..frontShader = shader
          ..frontSize = size;
      });
      _load(_backAsset, (shader, size) {
        _scene.backShader?.dispose();
        _scene
          ..backShader = shader
          ..backSize = size;
      });
    }
    if (!_scene.calm) _wake();
  }

  void _load(String asset, void Function(ui.ImageShader, Size) use) {
    final stream = AssetImage(asset).resolve(createLocalImageConfiguration(context));
    final listener = ImageStreamListener((info, _) {
      final image = info.image;
      use(
        ui.ImageShader(
          image,
          TileMode.clamp,
          TileMode.clamp,
          Matrix4.identity().storage,
          filterQuality: FilterQuality.medium,
        ),
        Size(image.width.toDouble(), image.height.toDouble()),
      );
      info.dispose();
      _scene.changed();
    }, onError: (_, _) {});
    stream.addListener(listener);
    _streams.add((stream, listener));
  }

  @override
  void didUpdateWidget(TearablePack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tearNow && !oldWidget.tearNow) _finishTear();
  }

  @override
  void dispose() {
    for (final (stream, listener) in _streams) {
      stream.removeListener(listener);
    }
    _ticker.dispose();
    _scene.dispose();
    super.dispose();
  }

  void _wake() {
    _idle = 0;
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    if (_scene.finishing) {
      if (_scene.ripTo(_scene.tip + dt * 1.5)) HapticFeedback.selectionClick();
      if (_scene.tip >= 1) _release();
    }
    _scene.step(dt);
    _idle += dt;
    final gone = (_scene.released ?? 0.0) > 2.2;
    // Con las animaciones apagadas solo se mueve mientras se toca.
    final still =
        _scene.calm &&
        _scene.grab == _Grab.none &&
        !_scene.finishing &&
        !_scene.closing &&
        _idle > 1;
    if (gone || still || _idle > _idleLimit) _ticker.stop();
  }

  /// Termina de rasgar solo (botón, lector de pantalla o fin del gesto).
  void _finishTear() {
    if (_torn || _scene.finishing) return;
    _scene
      ..touched = true
      ..closing = false
      ..grab = _Grab.none
      ..nearestTurn();
    if (_scene.calm) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _release());
      WidgetsBinding.instance.ensureVisualUpdate();
      return;
    }
    _scene.finishing = true;
    _wake();
  }

  void _release() {
    if (_torn || !mounted) return;
    setState(() => _torn = true);
    _scene.release();
    _wake();
    widget.onTorn();
  }

  /// Posición del dedo a lo largo de la tira: 0 a la izquierda, 1 a la derecha.
  double _along(double x) {
    const near = _camera / (_camera - 0.25);
    final reach = _unitPx * near * _halfWidth(_seam);
    return ((x - _size.width / 2) / reach + 1) / 2;
  }

  void _down(PointerDownEvent event) {
    if (_torn || _scene.finishing || _scene.grab != _Grab.none) return;
    _scene
      ..layout(_size, widget.height)
      ..touched = true
      ..yawSpeed = 0
      ..nearestTurn();
    final strip = _scene.project(0, _top - _seam * _tall * 0.5, 0);
    final onStrip =
        (event.localPosition.dy - strip.dy).abs() < max(36.0, _unitPx * 0.13);
    if (onStrip && cos(_scene.yaw) > 0.35) {
      _scene
        ..grab = _Grab.tear
        ..closing = false;
      _startAt = _along(event.localPosition.dx);
      _startTip = _scene.tip;
      _moved = false;
    } else {
      _scene.grab = _Grab.turn;
    }
    _wake();
  }

  void _move(PointerMoveEvent event) {
    if (_torn) return;
    _idle = 0;
    switch (_scene.grab) {
      case _Grab.none:
        return;
      case _Grab.turn:
        _scene
          ..yaw += event.delta.dx * 0.011
          ..yawSpeed = event.delta.dx * 0.011 * 60
          ..pitch = (_scene.pitch + event.delta.dy * 0.008).clamp(-1.1, 1.1);
      case _Grab.tear:
        final at = _along(event.localPosition.dx);
        if (!_moved) {
          if ((at - _startAt).abs() < 0.015) return;
          _moved = true;
          if (_startTip < 0.02) _scene.fromRight = at < _startAt;
        }
        // Desde el borde, el corte va justo bajo el dedo; desde más adentro,
        // lo alcanza en el otro borde.
        final right = _scene.fromRight;
        final room = max(right ? _startAt : 1 - _startAt, 0.45);
        final moved = (at - _startAt) * (right ? -1 : 1) / room;
        if (_scene.ripTo(_startTip + (1 - _startTip) * moved)) {
          HapticFeedback.selectionClick();
        }
        if (_scene.tip >= 0.97) _release();
    }
    _scene.changed();
  }

  void _up() {
    final grab = _scene.grab;
    _scene.grab = _Grab.none;
    if (_torn || grab != _Grab.tear) return;
    if (_scene.tip >= 0.4) {
      _finishTear();
    } else {
      _scene.closing = true;
      _wake();
    }
  }

  /// Una capa del sobre, que cae y se desvanece cuando las cartas ya salieron.
  Widget _layer({required bool behind}) => IgnorePointer(
    child: AnimatedBuilder(
      animation: widget.flight,
      builder: (context, child) {
        final drop = Curves.easeIn.transform(
          _unit((widget.flight.value - 0.3) / 0.4),
        );
        if (drop >= 1) return const SizedBox.shrink();
        return Opacity(
          opacity: 1 - drop * 0.8,
          child: Transform.translate(
            offset: Offset(0, widget.height * 1.1 * drop),
            child: child,
          ),
        );
      },
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _ScenePainter(_scene, widget.height, behind: behind),
          child: const SizedBox.expand(),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    _scene.glow = widget.glow;
    return LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        final stripHeight = max(48.0, _unitPx * 0.2);
        return Semantics(
          button: !_torn,
          label: _torn ? null : 'Sealed pack. Drag across the top to open it',
          excludeSemantics: !_torn,
          onTap: _torn ? null : _finishTear,
          // Se leen los punteros directamente para que ningún gesto vecino
          // compita con el rasgado.
          child: Listener(
            behavior: _torn
                ? HitTestBehavior.deferToChild
                : HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: (_) => _up(),
            onPointerCancel: (_) => _up(),
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(child: _layer(behind: true)),
                if (widget.contents case final contents?)
                  KeyedSubtree(
                    key: const ValueKey('pack-contents'),
                    child: contents,
                  ),
                Positioned.fill(child: _layer(behind: false)),
                // Zona de la tira, donde empieza el rasgado.
                if (!_torn)
                  Positioned(
                    key: const ValueKey('pack-strip'),
                    top:
                        _size.height / 2 -
                        (_top - _seam * _tall * 0.5) * _unitPx -
                        stripHeight / 2,
                    width: _unitPx,
                    height: stripHeight,
                    child: const MouseRegion(
                      key: ValueKey('pack-sealed'),
                      cursor: SystemMouseCursors.grab,
                      child: SizedBox.expand(),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
