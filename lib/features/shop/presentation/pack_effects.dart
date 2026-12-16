import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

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

/// Proporción ancho/alto de la imagen del sobre (`assets/packs`).
const packAspect = 600 / 1075;

/// Alto de la tira sellada respecto del alto del sobre (59 de 1075 px).
const _stripFraction = 59 / 1075;

/// Perspectiva de las piezas 3D.
const _perspective = 0.0017;

const _packAsset = 'assets/packs/pack.png';
const _packTopAsset = 'assets/packs/pack-top.png';
const _packBaseAsset = 'assets/packs/pack-base.png';
const _packLogoAsset = 'assets/packs/pack-logo.png';

/// Shader del reflejo holográfico del papel metálico. Se carga una sola vez;
/// si falla (por ejemplo en un entorno sin soporte), queda en null y el sobre
/// usa un degradado de reemplazo.
Future<ui.FragmentProgram?>? _foilProgram;

Future<ui.FragmentProgram?> _loadFoil() => _foilProgram ??= () async {
  try {
    return await ui.FragmentProgram.fromAsset('shaders/foil.frag');
  } on Object {
    return null;
  }
}();

/// El sobre en 3D, hecho con la imagen real: se inclina según [tilt] con
/// perspectiva, un reflejo brillante lo barre según el ángulo y, a medida
/// que [tear] sube de 0 a 1, la tira sellada de arriba se arranca, sale
/// girando y el sobre se abre dejando salir luz. Debajo lleva una sombra en
/// el piso que se mueve con la inclinación.
class PackView3D extends StatefulWidget {
  /// Crea el sobre con el [height] dado; el ancho sale de la proporción de la
  /// imagen.
  const PackView3D({
    super.key,
    required this.height,
    required this.tear,
    this.tilt = Offset.zero,
    this.glow = AppColors.primaryStart,
  });

  /// Alto del sobre.
  final double height;

  /// Cuánto se arrancó la tira, de 0 a 1.
  final double tear;

  /// Inclinación hacia el puntero, de -1 a 1 en cada eje.
  final Offset tilt;

  /// Color de la luz que sale por la abertura: el de la mejor carta.
  final Color glow;

  @override
  State<PackView3D> createState() => _PackView3DState();
}

class _PackView3DState extends State<PackView3D> {
  ui.FragmentProgram? _program;

  @override
  void initState() {
    super.initState();
    _loadFoil().then((program) {
      if (mounted && program != null) setState(() => _program = program);
    });
  }

  double get width => widget.height * packAspect;

  /// Foil holográfico sobre el papel: un reflejo que sigue al puntero. Con
  /// el shader cargado usa `foil.frag`; si no, un degradado que barre.
  Widget _foil(String asset, double boxHeight, Offset tilt) => ShaderMask(
    blendMode: BlendMode.srcATop,
    shaderCallback: (rect) {
      final program = _program;
      if (program != null) {
        return (program.fragmentShader()
              ..setFloat(0, rect.width)
              ..setFloat(1, rect.height)
              ..setFloat(2, (0.5 + tilt.dx * 0.5).clamp(0.0, 1.0))
              ..setFloat(3, (0.5 + tilt.dy * 0.5).clamp(0.0, 1.0)))
            as ui.Shader;
      }
      final shift = (0.5 + tilt.dx * 0.45 - tilt.dy * 0.15).clamp(0.0, 1.0);
      return LinearGradient(
        begin: Alignment(-2.4 + shift * 4.8, -1),
        end: Alignment(-1.0 + shift * 4.8, 1),
        colors: [
          Colors.white.withValues(alpha: 0),
          const Color(0xFFBFF4FF).withValues(alpha: 0.18),
          Colors.white.withValues(alpha: 0.55),
          const Color(0xFFFFE9B8).withValues(alpha: 0.18),
          Colors.white.withValues(alpha: 0),
        ],
        stops: const [0, 0.35, 0.5, 0.65, 1],
      ).createShader(rect);
    },
    child: Image.asset(
      asset,
      width: width,
      height: boxHeight,
      fit: BoxFit.fill,
    ),
  );

  /// Capas del cuerpo con paralaje: el fondo casi no se mueve, el logo se
  /// desplaza más y se agranda un poco, y los destellos aún más.
  Widget _layers(double bodyHeight, Offset tilt) => SizedBox(
    width: width,
    height: bodyHeight,
    child: Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        // La imagen está impresa en la bolsa: el logo va pegado al fondo y se
        // mueve exactamente con él (sin paralaje).
        _foil(_packBaseAsset, bodyHeight, tilt),
        Image.asset(
          _packLogoAsset,
          width: width,
          height: bodyHeight,
          fit: BoxFit.fill,
        ),
      ],
    ),
  );

  /// Abomba el cuerpo como una bolsa de papel metálico: se parte en franjas
  /// verticales y cada una se adelanta y se gira un poco según su lugar, así
  /// el centro queda más cerca y los costados se doblan hacia atrás.
  Widget _bulged(double bodyHeight, Offset tilt, Widget content) {
    const n = 16;
    final stripWidth = width / n;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (var i = 0; i < n; i++)
          Positioned(
            left: i * stripWidth - 0.6,
            width: stripWidth + 1.2,
            top: 0,
            height: bodyHeight,
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..translateByDouble(
                  0,
                  0,
                  -pow((i + 0.5) / n * 2 - 1, 2) * 16,
                  1,
                )
                ..rotateY(((i + 0.5) / n * 2 - 1) * 0.2),
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment(-1 + 2 * i / (n - 1), 0),
                  minWidth: width,
                  maxWidth: width,
                  child: content,
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final height = widget.height;
    final tear = widget.tear;
    final tilt = widget.tilt;
    final glow = widget.glow;
    final stripHeight = height * _stripFraction;
    final bodyHeight = height - stripHeight;

    // Grosor: copias oscuras con la silueta del sobre, detrás de él, que se
    // ven al inclinarlo.
    final slabs = [
      for (var k = 5; k >= 1; k--)
        Positioned.fill(
          child: Transform(
            transform: Matrix4.translationValues(0, 0, -k * 1.7),
            child: ColorFiltered(
              colorFilter: ColorFilter.mode(
                Color.lerp(
                  const Color(0xFF062B33),
                  const Color(0xFF0F5561),
                  k / 5,
                )!,
                BlendMode.srcATop,
              ),
              child: Image.asset(_packAsset, fit: BoxFit.fill),
            ),
          ),
        ),
    ];

    final body = Transform.translate(
      offset: Offset(0, stripHeight * 0.12 * tear),
      child: _bulged(bodyHeight, tilt, _layers(bodyHeight, tilt)),
    );
    final strip = Transform(
      alignment: Alignment.bottomLeft,
      transform: Matrix4.identity()
        ..translateByDouble(
          tear * width * 0.7,
          -tear * stripHeight * 3,
          50 * tear,
          1,
        )
        ..rotateZ(-tear * 0.9)
        ..rotateY(tear * 2.4)
        ..rotateX(-tear * 0.7),
      child: Opacity(
        opacity: (1.6 - tear * 1.6).clamp(0.0, 1.0),
        child: _bulged(
          stripHeight,
          tilt,
          _foil(_packTopAsset, stripHeight, tilt),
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
              offset: Offset(-tilt.dx * 18, 0),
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
                ..rotateX(-tilt.dy * 0.4 - tear * 0.25)
                ..rotateY(tilt.dx * 0.62 + tear * 0.35),
              child: SizedBox(
                width: width,
                height: height,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ...slabs,
                    // Luz que sale por la abertura al arrancar la tira.
                    if (tear > 0)
                      Positioned(
                        left: width * 0.08,
                        width: width * 0.84 * tear.clamp(0.05, 1.0),
                        top: stripHeight - 8,
                        height: 16,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            color: Colors.white.withValues(alpha: 0.9 * tear),
                            boxShadow: [
                              BoxShadow(
                                color: glow.withValues(alpha: tear),
                                blurRadius: 30 * tear,
                                spreadRadius: 7 * tear,
                              ),
                            ],
                          ),
                        ),
                      ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: bodyHeight,
                      child: body,
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      height: stripHeight,
                      child: strip,
                    ),
                    // Línea de corte: sombra bajo la tira y marcas punteadas,
                    // con una muesca a un lado donde empieza el rasgado.
                    Positioned(
                      left: 0,
                      right: 0,
                      top: stripHeight - 3,
                      height: 14,
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: (1 - tear * 2.5).clamp(0.0, 1.0),
                          child: CustomPaint(painter: _TearLinePainter()),
                        ),
                      ),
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
    required this.height,
    required this.glow,
    required this.onTorn,
    this.tearNow = false,
  });

  /// Si es verdadero, el sobre se arranca solo (por ejemplo con un botón).
  final bool tearNow;

  /// Alto del sobre; el ancho sale de la proporción de su imagen.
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
  void didUpdateWidget(TearablePack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tearNow && !oldWidget.tearNow) _tearOff();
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

  /// Margen extra alrededor del sobre que también cuenta para el corte.
  static const _hitMargin = 28.0;

  /// Cuánto hay que deslizar en horizontal para cortar: el 60 % del ancho.
  double get _span => widget.height * packAspect * 0.6;

  /// Distancia horizontal deslizada en el gesto actual.
  double _dist = 0;

  void _endDrag() {
    if (_torn || !_dragging) return;
    if (_drag >= 0.66) {
      _tearOff();
    } else {
      _springBack();
    }
  }

  void _setTilt(Offset local) => setState(
    () => _tilt = Offset(
      ((local.dx - _hitMargin) / (widget.height * packAspect) * 2 - 1).clamp(
        -1.0,
        1.0,
      ),
      ((local.dy - _hitMargin) / widget.height * 2 - 1).clamp(-1.0, 1.0),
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
        // Se leen los punteros directamente (en vez de un reconocedor de
        // arrastre) para que ningún gesto vecino compita con el corte, con
        // mouse o con el dedo. El área se extiende más allá del sobre.
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (_) {
            if (_torn) return;
            _tearController.stop();
            _dragging = true;
            _drag = _tearController.value;
            _dist = _drag * _span;
          },
          onPointerMove: (event) {
            if (_torn || !_dragging) return;
            setState(() {
              _dist += event.delta.dx.abs();
              _drag = (_dist / _span).clamp(0.0, 1.0);
              _tilt = Offset(
                (event.delta.dx / 12 + _tilt.dx).clamp(-1.0, 1.0),
                _tilt.dy,
              );
            });
            if (_drag >= 1) _tearOff();
          },
          onPointerUp: (_) => _endDrag(),
          onPointerCancel: (_) => _endDrag(),
          child: Padding(
            padding: const EdgeInsets.all(_hitMargin),
            // Sigue al puntero con un poco de retraso, como un sobre en la mano.
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.topCenter,
              children: [
                TweenAnimationBuilder<Offset>(
                  tween: Tween<Offset>(
                    end: _hovering || _dragging || _torn
                        ? _tilt
                        : Offset(
                            sin(_sway.value * pi * 2 - pi / 2) * 0.3,
                            cos(_sway.value * pi) * 0.06,
                          ),
                  ),
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  builder: (context, tilt, _) => PackView3D(
                    height: widget.height,
                    tear: _tear,
                    tilt: tilt,
                    glow: widget.glow,
                  ),
                ),
                // Pista: una luz que corre por la tira invitando a deslizar.
                if (!_torn && !_dragging && !_hovering && _tear == 0)
                  Positioned(
                    top: widget.height * _stripFraction * 0.5 - 2,
                    left:
                        widget.height * packAspect * (0.1 + 0.7 * _sway.value),
                    child: IgnorePointer(
                      child: Container(
                        width: 34,
                        height: 4,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          color: Colors.white.withValues(alpha: 0.9),
                          boxShadow: [
                            BoxShadow(
                              color: widget.glow.withValues(alpha: 0.9),
                              blurRadius: 12,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Línea de rasgado entre la tira de arriba y el cuerpo del sobre.
class _TearLinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // Sombra suave que separa la tira del cuerpo.
    canvas.drawRect(
      Rect.fromLTWH(0, 3, size.width, 11),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x66000000), Color(0x00000000)],
        ).createShader(Rect.fromLTWH(0, 3, size.width, 11)),
    );
    // Marcas punteadas de la perforación.
    final dash = Paint()
      ..color = const Color(0xCCFFFFFF)
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    final dark = Paint()
      ..color = const Color(0x66000000)
      ..strokeWidth = 1.4;
    for (var x = size.width * 0.07; x < size.width * 0.93; x += 8) {
      canvas.drawLine(Offset(x, 3), Offset(x + 4, 3), dark);
      canvas.drawLine(Offset(x, 2), Offset(x + 4, 2), dash);
    }
    // Muesca donde empieza el rasgado.
    final notch = Path()
      ..moveTo(size.width * 0.02, 2)
      ..lineTo(size.width * 0.07, -3)
      ..lineTo(size.width * 0.07, 7)
      ..close();
    canvas.drawPath(notch, Paint()..color = const Color(0xAA000000));
  }

  @override
  bool shouldRepaint(_TearLinePainter oldDelegate) => false;
}
