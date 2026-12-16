import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/card_back.dart';

/// Sobre de foil: el arte del dorso oficial a sangre en todo el frente, con
/// sellos finos y rayados arriba y abajo, esquinas suaves, un leve abombado y
/// un reflejo metálico que lo barre. [shine] va de 0 a 1 y mueve el reflejo.
class SealedPack extends StatelessWidget {
  /// Crea el sobre con el tamaño dado.
  const SealedPack({
    super.key,
    required this.width,
    required this.height,
    this.shine = 0.5,
    this.glow = AppColors.primaryStart,
  });

  /// Ancho del sobre.
  final double width;

  /// Alto del sobre.
  final double height;

  /// Posición del reflejo, de 0 (izquierda) a 1 (derecha).
  final double shine;

  /// Color del resplandor que lo rodea.
  final Color glow;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(width * 0.06);
    return SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(color: glow.withValues(alpha: 0.35), blurRadius: 24),
          ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // El arte del dorso, a sangre.
              Image.asset(cardBackAsset, fit: BoxFit.cover),
              // Abombado: el foil se infla en el centro y se oscurece en los
              // bordes.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(-0.2, -0.3),
                    radius: 1.1,
                    colors: [
                      Color(0x26FFFFFF),
                      Color(0x00000000),
                      Color(0x66000000),
                    ],
                    stops: [0, 0.5, 1],
                  ),
                ),
              ),
              // Sellos con rayado fino, arriba y abajo.
              CustomPaint(painter: _CrimpPainter(height * 0.055)),
              // Reflejo metálico que barre el foil.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment(-2.2 + shine * 4.4, -1),
                    end: Alignment(-0.9 + shine * 4.4, 1),
                    colors: [
                      Colors.white.withValues(alpha: 0),
                      const Color(0xFFBFE9FF).withValues(alpha: 0.22),
                      Colors.white.withValues(alpha: 0.5),
                      const Color(0xFFFFD6F2).withValues(alpha: 0.22),
                      Colors.white.withValues(alpha: 0),
                    ],
                    stops: const [0, 0.35, 0.5, 0.65, 1],
                  ),
                ),
              ),
              // Filo claro en el borde.
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.35),
                    width: 1.2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sellos del sobre: dos franjas con rayas verticales finas, como el foil
/// prensado, con un filo de luz y uno de sombra.
class _CrimpPainter extends CustomPainter {
  const _CrimpPainter(this.band);

  final double band;

  @override
  void paint(Canvas canvas, Size size) {
    void paintBand(double top) {
      final rect = Rect.fromLTWH(0, top, size.width, band);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x66FFFFFF), Color(0x33C9D2DA), Color(0x66000000)],
          ).createShader(rect),
      );
      final dark = Paint()
        ..color = Colors.black.withValues(alpha: 0.22)
        ..strokeWidth = 1;
      final light = Paint()
        ..color = Colors.white.withValues(alpha: 0.3)
        ..strokeWidth = 1;
      for (var x = 1.0; x < size.width; x += 3) {
        canvas
          ..drawLine(Offset(x, top), Offset(x, top + band), dark)
          ..drawLine(Offset(x + 1, top), Offset(x + 1, top + band), light);
      }
    }

    paintBand(0);
    paintBand(size.height - band);
  }

  @override
  bool shouldRepaint(_CrimpPainter old) => old.band != band;
}

/// Resplandor que late detrás de una carta boca abajo, con el color de su
/// Rarity: avisa qué tan buena es antes de darla vuelta. Late unas veces y se
/// queda quieto, para no mantener la pantalla ocupada para siempre.
class PulseAura extends StatefulWidget {
  /// Crea el resplandor de [color]; [strength] va de 0 a 1.
  const PulseAura({super.key, required this.color, required this.strength});

  /// Color del resplandor.
  final Color color;

  /// Fuerza del resplandor, de 0 a 1.
  final double strength;

  @override
  State<PulseAura> createState() => _PulseAuraState();
}

class _PulseAuraState extends State<PulseAura>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!MediaQuery.disableAnimationsOf(context)) {
      _controller.repeat(reverse: true, count: 40);
    } else {
      _controller.value = 0.6;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final pulse = 0.55 + 0.45 * _controller.value;
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: 0.85 * pulse),
                blurRadius: 18 + 26 * widget.strength * pulse,
                spreadRadius: 1 + 6 * widget.strength * pulse,
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// Perspectiva suave de las piezas 3D (sobre y cartas).
const _perspective = 0.0017;

/// Alto relativo de la tira que se arranca de arriba del sobre.
const _stripFraction = 0.17;

/// El sobre en 3D: un cuerpo con grosor que se inclina según [tilt] y, a
/// medida que [tear] sube de 0 a 1, su tira de arriba se arranca, se tuerce y
/// se va, y el sobre se abre. Debajo lleva una sombra en el piso que se
/// mueve con la inclinación.
class PackView3D extends StatelessWidget {
  /// Crea el sobre con el tamaño dado.
  const PackView3D({
    super.key,
    required this.width,
    required this.height,
    required this.tear,
    this.tilt = Offset.zero,
    this.glow = AppColors.primaryStart,
  });

  /// Ancho del sobre.
  final double width;

  /// Alto del sobre.
  final double height;

  /// Cuánto se arrancó la tira, de 0 a 1.
  final double tear;

  /// Inclinación hacia el puntero, de -1 a 1 en cada eje.
  final Offset tilt;

  /// Color del brillo que sale por la abertura: el de la mejor carta.
  final Color glow;

  @override
  Widget build(BuildContext context) {
    final stripHeight = height * _stripFraction;
    Widget full() => SealedPack(
      width: width,
      height: height,
      shine: 0.5 + tilt.dx * 0.4,
      glow: glow,
    );
    // Grosor: capas oscuras detrás del sobre, que se ven al inclinarlo.
    final slabs = [
      for (var k = 4; k >= 1; k--)
        Transform(
          transform: Matrix4.translationValues(0, 0, -k * 1.6),
          child: SizedBox(
            width: width,
            height: height,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: Color.lerp(
                  const Color(0xFF6F7A86),
                  const Color(0xFFC9D2DA),
                  k / 4,
                ),
              ),
            ),
          ),
        ),
    ];
    final body = Transform.translate(
      offset: Offset(0, stripHeight * 0.1 * tear),
      child: ClipRect(
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1 - _stripFraction,
          child: full(),
        ),
      ),
    );
    final strip = Transform(
      alignment: Alignment.bottomLeft,
      transform: Matrix4.identity()
        ..translateByDouble(
          tear * width * 0.7,
          -tear * stripHeight * 2.2,
          40 * tear,
          1,
        )
        ..rotateZ(-tear * 0.9)
        ..rotateY(tear * 2.4)
        ..rotateX(-tear * 0.7),
      child: Opacity(
        opacity: (1.6 - tear * 1.6).clamp(0.0, 1.0),
        child: ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: _stripFraction,
            child: full(),
          ),
        ),
      ),
    );
    return SizedBox(
      width: width,
      height: height + 24,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          // Sombra en el piso: se mueve al lado contrario de la inclinación.
          Positioned(
            bottom: 0,
            child: Transform.translate(
              offset: Offset(-tilt.dx * 16, 0),
              child: Container(
                width: width * 0.8,
                height: 14,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(40),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.55),
                      blurRadius: 18,
                      spreadRadius: 2,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, _perspective)
                ..rotateX(-tilt.dy * 0.45 - tear * 0.25)
                ..rotateY(tilt.dx * 0.7 + tear * 0.35),
              child: SizedBox(
                width: width,
                height: height,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (final slab in slabs) Positioned.fill(child: slab),
                    // Luz que sale por la abertura al arrancar la tira.
                    if (tear > 0)
                      Positioned(
                        left: width * 0.04,
                        right: width * 0.04,
                        top: stripHeight - 6,
                        height: 14,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            color: Colors.white.withValues(alpha: 0.9 * tear),
                            boxShadow: [
                              BoxShadow(
                                color: glow.withValues(alpha: tear),
                                blurRadius: 28 * tear,
                                spreadRadius: 6 * tear,
                              ),
                            ],
                          ),
                        ),
                      ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: height - stripHeight,
                      child: body,
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      height: stripHeight,
                      child: strip,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sobre que el alumno abre arrastrando la tira de arriba (o con un toque).
///
/// Mientras se arrastra, [onProgress] avisa cuánto se arrancó; si suelta a
/// medias, la tira vuelve. Al completarse llama a [onTorn] una sola vez. Se
/// inclina hacia el puntero y se mece un poco mientras espera.
class TearablePack extends StatefulWidget {
  /// Crea el sobre.
  const TearablePack({
    super.key,
    required this.width,
    required this.height,
    required this.glow,
    required this.onTorn,
  });

  /// Ancho del sobre.
  final double width;

  /// Alto del sobre.
  final double height;

  /// Color del brillo de la abertura.
  final Color glow;

  /// El sobre se terminó de abrir.
  final VoidCallback onTorn;

  @override
  State<TearablePack> createState() => _TearablePackState();
}

class _TearablePackState extends State<TearablePack>
    with TickerProviderStateMixin {
  late final AnimationController _tearController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );
  late final AnimationController _sway = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );
  double _drag = 0;
  Offset _tilt = Offset.zero;
  bool _hovering = false;
  bool _torn = false;
  bool _dragging = false;

  double get _tear => _dragging ? _drag : _tearController.value;

  @override
  void initState() {
    super.initState();
    _tearController.addListener(() => setState(() {}));
    _sway.addListener(() => setState(() {}));
    _tearController.addStatusListener((status) {
      if (status == AnimationStatus.completed) _finish();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Se mece despacio mientras espera: unas 30 veces y se queda quieto.
    if (!MediaQuery.disableAnimationsOf(context) && !_sway.isAnimating) {
      _sway.repeat(reverse: true, count: 30);
    }
  }

  @override
  void dispose() {
    _sway.dispose();
    _tearController.dispose();
    super.dispose();
  }

  void _finish() {
    if (_torn) return;
    _torn = true;
    widget.onTorn();
  }

  /// Termina de arrancar la tira con una animación (toque o fin de arrastre).
  void _tearOff() {
    if (_torn) return;
    _dragging = false;
    if (MediaQuery.disableAnimationsOf(context)) {
      _tearController.value = 1;
      return;
    }
    _tearController.forward(from: _drag.clamp(0.0, 1.0));
  }

  void _springBack() {
    _dragging = false;
    _tearController.value = _drag;
    _tearController.reverse();
  }

  void _setTilt(Offset local) => setState(
    () => _tilt = Offset(
      (local.dx / widget.width * 2 - 1).clamp(-1.0, 1.0),
      (local.dy / widget.height * 2 - 1).clamp(-1.0, 1.0),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.grab,
      onHover: (event) {
        _hovering = true;
        _setTilt(event.localPosition);
      },
      onExit: (_) => setState(() {
        _hovering = false;
        _tilt = Offset.zero;
      }),
      child: Semantics(
        button: true,
        label: 'Sealed pack. Drag across the top to open it',
        excludeSemantics: true,
        onTap: _tearOff,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _tearOff,
          onPanStart: (_) {
            if (_torn) return;
            _tearController.stop();
            _dragging = true;
            _drag = _tearController.value;
          },
          onPanUpdate: (details) {
            if (_torn) return;
            setState(() {
              _drag = (_drag + details.delta.dx.abs() / (widget.width * 0.9))
                  .clamp(0.0, 1.0);
              _tilt = Offset(
                (details.delta.dx / 12 + _tilt.dx).clamp(-1.0, 1.0),
                _tilt.dy,
              );
            });
            if (_drag >= 1) _tearOff();
          },
          onPanEnd: (_) {
            if (_torn) return;
            if (_drag >= 0.55) {
              _tearOff();
            } else {
              _springBack();
            }
          },
          child: PackView3D(
            width: widget.width,
            height: widget.height,
            tear: _tear,
            tilt: _hovering || _dragging || _torn
                ? _tilt
                : Offset(
                    sin(_sway.value * pi * 2 - pi / 2) * 0.45,
                    cos(_sway.value * pi) * 0.12,
                  ),
            glow: widget.glow,
          ),
        ),
      ),
    );
  }
}
