import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import 'touch_hover.dart';

/// Piezas de "interfaz de juego" del panel del profesor: marcos biselados con
/// filete dorado, brasas de fondo, tarjetas que se inclinan, cupones y una
/// ilustración para los estados vacíos.
///
/// Todo es solo visual y respeta "quitar animaciones" del sistema.

/// Dorado apagado de los filetes y adornos (el brillante es
/// [AppColors.primaryStart]).
const gold = Color(0xFFD9B35A);

/// Forma biselada (esquinas cortadas) de los marcos del panel.
ShapeBorder bevelShape({double cut = 14, Color? line, double width = 1.5}) =>
    BeveledRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(cut)),
      side: line == null
          ? BorderSide.none
          : BorderSide(color: line, width: width),
    );

/// Brasas que suben despacio sobre un patrón de rombos muy tenue, para que el
/// fondo tenga vida.
///
/// Las brasas se mueven durante 90 segundos y luego se quedan quietas: así no
/// mantienen la pantalla ocupada para siempre. Con "quitar animaciones" solo
/// se ve el patrón.
class EmberField extends StatefulWidget {
  /// Crea el fondo con [child] encima.
  const EmberField({super.key, required this.child});

  /// Contenido de la pantalla.
  final Widget child;

  @override
  State<EmberField> createState() => _EmberFieldState();
}

class _EmberFieldState extends State<EmberField>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 90),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!AppMotion.reduced(context)) _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(painter: _LatticePainter(), size: Size.infinite),
        ),
      ),
      ExcludeSemantics(
        child: IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _EmberPainter(_controller),
              size: Size.infinite,
            ),
          ),
        ),
      ),
      widget.child,
    ],
  );
}

class _LatticePainter extends CustomPainter {
  const _LatticePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.lavender.withValues(alpha: 0.05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    const step = 56.0;
    for (var x = 0.0; x < size.width + step; x += step) {
      for (var y = 0.0; y < size.height + step; y += step) {
        final c = Offset(x, y);
        canvas.drawPath(
          Path()
            ..moveTo(c.dx, c.dy - 10)
            ..lineTo(c.dx + 10, c.dy)
            ..lineTo(c.dx, c.dy + 10)
            ..lineTo(c.dx - 10, c.dy)
            ..close(),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Ember {
  const _Ember(this.x, this.speed, this.phase, this.size, this.warm);

  final double x;
  final double speed;
  final double phase;
  final double size;
  final bool warm;
}

class _EmberPainter extends CustomPainter {
  _EmberPainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  static final _embers = () {
    final random = math.Random(7);
    return [
      for (var i = 0; i < 34; i++)
        _Ember(
          random.nextDouble(),
          0.012 + random.nextDouble() * 0.03,
          random.nextDouble(),
          1.2 + random.nextDouble() * 2.6,
          random.nextBool(),
        ),
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final seconds = animation.value * 90;
    for (final ember in _embers) {
      final progress = (seconds * ember.speed + ember.phase) % 1;
      final y = size.height * (1 - progress);
      final x =
          size.width * ember.x + math.sin(seconds * 0.6 + ember.phase * 9) * 18;
      // Nacen y se apagan suavemente en los extremos.
      final fade = math.sin(progress * math.pi);
      final color = ember.warm ? AppColors.orange : AppColors.accent;
      canvas.drawCircle(
        Offset(x, y),
        ember.size * 3,
        Paint()
          ..color = color.withValues(alpha: 0.12 * fade)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
      canvas.drawCircle(
        Offset(x, y),
        ember.size,
        Paint()..color = color.withValues(alpha: 0.7 * fade),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _EmberPainter oldDelegate) => false;
}

/// Marco del panel: esquinas cortadas, doble filete (morado y dorado) y un
/// rombo dorado en cada esquina, como el marco de una carta o de un menú de
/// juego.
class FramedPanel extends StatelessWidget {
  /// Crea el marco con su [child].
  const FramedPanel({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.cut = 18,
  });

  /// Contenido.
  final Widget child;

  /// Margen interior.
  final EdgeInsetsGeometry padding;

  /// Tamaño de la esquina cortada.
  final double cut;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _FramePainter(cut),
    child: ClipPath(
      clipper: ShapeBorderClipper(shape: bevelShape(cut: cut)),
      child: Padding(padding: padding, child: child),
    ),
  );
}

class _FramePainter extends CustomPainter {
  const _FramePainter(this.cut);

  final double cut;

  Path _bevel(Rect r, double c) => Path()
    ..moveTo(r.left + c, r.top)
    ..lineTo(r.right - c, r.top)
    ..lineTo(r.right, r.top + c)
    ..lineTo(r.right, r.bottom - c)
    ..lineTo(r.right - c, r.bottom)
    ..lineTo(r.left + c, r.bottom)
    ..lineTo(r.left, r.bottom - c)
    ..lineTo(r.left, r.top + c)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final outer = _bevel(rect, cut);
    canvas.drawPath(
      outer,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF231E3B), Color(0xFF171329)],
        ).createShader(rect),
    );
    canvas.drawPath(
      outer,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF4B3C7A),
    );
    canvas.drawPath(
      _bevel(rect.deflate(6), cut - 3),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = gold.withValues(alpha: 0.38),
    );
    final gem = Paint()..color = AppColors.primaryStart;
    for (final c in [
      Offset(cut, 0),
      Offset(size.width - cut, 0),
      Offset(cut, size.height),
      Offset(size.width - cut, size.height),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy - 4)
          ..lineTo(c.dx + 4, c.dy)
          ..lineTo(c.dx, c.dy + 4)
          ..lineTo(c.dx - 4, c.dy)
          ..close(),
        gem,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FramePainter oldDelegate) =>
      oldDelegate.cut != cut;
}

/// Filete dorado con un rombo en el centro, para separar zonas.
class GoldRule extends StatelessWidget {
  /// Crea el filete.
  const GoldRule({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 10,
      child: CustomPaint(painter: _RulePainter(), size: Size.infinite),
    ),
  );
}

class _RulePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.center(Offset.zero);
    final line = Paint()
      ..shader = LinearGradient(
        colors: [gold.withValues(alpha: 0), gold, gold.withValues(alpha: 0)],
      ).createShader(Offset.zero & size)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, mid.dy), Offset(size.width, mid.dy), line);
    canvas.drawPath(
      Path()
        ..moveTo(mid.dx, mid.dy - 4)
        ..lineTo(mid.dx + 4, mid.dy)
        ..lineTo(mid.dx, mid.dy + 4)
        ..lineTo(mid.dx - 4, mid.dy)
        ..close(),
      Paint()..color = AppColors.primaryStart,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Medallón redondo con anillo dorado y un ícono, para encabezados y avatares.
class Medallion extends StatelessWidget {
  /// Crea el medallón.
  const Medallion({
    super.key,
    this.icon,
    this.letter,
    this.size = 52,
    this.ring = gold,
  });

  /// Ícono central.
  final IconData? icon;

  /// Letra central (en vez del ícono).
  final String? letter;

  /// Diámetro.
  final double size;

  /// Color del anillo.
  final Color ring;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const RadialGradient(
          center: Alignment(-0.3, -0.4),
          colors: [Color(0xFF8B5CF6), AppColors.accent, Color(0xFF3B1B8A)],
        ),
        border: Border.all(color: ring, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: AppColors.accent.withValues(alpha: 0.55),
            blurRadius: 16,
          ),
        ],
      ),
      child: letter != null
          ? Text(
              letter!,
              style: TextStyle(
                fontFamily: 'Fredoka',
                fontWeight: FontWeight.w700,
                fontSize: size * 0.44,
                color: AppColors.textPrimary,
              ),
            )
          : Icon(icon, color: AppColors.textPrimary, size: size * 0.48),
    ),
  );
}

/// Envuelve una tarjeta para que se levante y se incline hacia donde está el
/// mouse o el dedo, con un reflejo que sigue al puntero, como una carta
/// holográfica. Al soltarla vuelve suave a reposo.
class TiltCard extends StatefulWidget {
  /// Crea el efecto sobre [child]. [glow] es el color del resplandor.
  const TiltCard({
    super.key,
    required this.child,
    this.glow = AppColors.accent,
    this.radius = 12,
    this.enabled = true,
    this.glare = true,
    this.holo = false,
    this.idleGlow = 0.18,
  });

  /// Tarjeta.
  final Widget child;

  /// Color del resplandor.
  final Color glow;

  /// Radio de las esquinas.
  final double radius;

  /// Si reacciona al mouse (una carta desactivada casi no).
  final bool enabled;

  /// Si muestra el reflejo blanco que sigue al puntero.
  final bool glare;

  /// Si tiene reflejo holográfico (arcoíris) que se mueve con el puntero:
  /// para las cartas épicas y legendarias.
  final bool holo;

  /// Intensidad del resplandor en reposo, de 0 (carta plana) a 1.
  final double idleGlow;

  @override
  State<TiltCard> createState() => _TiltCardState();
}

class _TiltCardState extends State<TiltCard> {
  Offset _pointer = Offset.zero;
  bool _hovered = false;

  void _move(Offset local) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final size = box.size;
    if (size.isEmpty) return;
    setState(() {
      _hovered = true;
      _pointer = Offset(
        (local.dx / size.width * 2 - 1).clamp(-1, 1),
        (local.dy / size.height * 2 - 1).clamp(-1, 1),
      );
    });
  }

  void _leave() => setState(() => _hovered = false);

  @override
  Widget build(BuildContext context) {
    final active = _hovered && widget.enabled && !AppMotion.reduced(context);
    // Sigue rápido al puntero y vuelve más lento a reposo al soltarla.
    final duration = AppMotion.of(
      context,
      Duration(milliseconds: active ? 140 : 300),
    );
    final tilt = Matrix4.identity()
      ..setEntry(3, 2, 0.0012)
      ..rotateX(active ? -_pointer.dy * 0.13 : 0)
      ..rotateY(active ? _pointer.dx * 0.13 : 0);
    // Sin LayoutBuilder: así sirve dentro de un IntrinsicHeight.
    return Builder(
      builder: (context) {
        return MouseRegion(
          onHover: (event) => _move(event.localPosition),
          onEnter: (event) => _move(event.localPosition),
          onExit: (_) => _leave(),
          child: TouchHover(
            enabled: widget.enabled,
            onMove: _move,
            onActive: (down) {
              if (!down) _leave();
            },
            child: AnimatedSlide(
              duration: duration,
              curve: Curves.easeOut,
              offset: active ? const Offset(0, -0.025) : Offset.zero,
              child: AnimatedScale(
                duration: duration,
                scale: active ? 1.04 : 1,
                child: AnimatedContainer(
                  duration: duration,
                  curve: Curves.easeOut,
                  transform: tilt,
                  transformAlignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(widget.radius),
                    boxShadow: [
                      BoxShadow(
                        color: widget.glow.withValues(
                          alpha: active ? 0.6 : widget.idleGlow,
                        ),
                        blurRadius: active ? 30 : 12,
                        offset: Offset(
                          active ? -_pointer.dx * 8 : 0,
                          active ? 12 : 4,
                        ),
                      ),
                    ],
                  ),
                  // `passthrough`: el contenido ocupa todo el espacio de la tarjeta;
                  // si no, queda más angosto y el resplandor sobresale.
                  // El reflejo se anima hacia el puntero (o hacia el centro al
                  // soltarla), así no salta al levantar el dedo.
                  child: TweenAnimationBuilder<Offset>(
                    tween: Tween<Offset>(end: active ? _pointer : Offset.zero),
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    builder: (context, pointer, child) =>
                        TweenAnimationBuilder<double>(
                          tween: Tween<double>(end: active ? 1 : 0),
                          duration: duration,
                          curve: Curves.easeOutCubic,
                          builder: (context, level, child) => Stack(
                            fit: StackFit.passthrough,
                            children: [
                              child!,
                              if (widget.holo)
                                Positioned.fill(
                                  child: IgnorePointer(
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(
                                          widget.radius,
                                        ),
                                        backgroundBlendMode: BlendMode.overlay,
                                        gradient: _holoGradient(
                                          pointer,
                                          0.07 + 0.15 * level,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              if (widget.glare && level > 0)
                                Positioned.fill(
                                  child: IgnorePointer(
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(
                                          widget.radius,
                                        ),
                                        gradient: RadialGradient(
                                          center: Alignment(
                                            pointer.dx,
                                            pointer.dy,
                                          ),
                                          radius: 0.9,
                                          colors: [
                                            Colors.white.withValues(
                                              alpha: 0.22 * level,
                                            ),
                                            Colors.white.withValues(alpha: 0),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          child: child,
                        ),
                    child: widget.child,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Degradado arcoíris que se desplaza con la posición del puntero, para el
/// reflejo holográfico de las cartas épicas y legendarias.
LinearGradient _holoGradient(Offset pointer, double alpha) => LinearGradient(
  begin: Alignment(-1 + pointer.dx * 1.4, -1 + pointer.dy * 1.4),
  end: Alignment(1 + pointer.dx * 1.4, 1 + pointer.dy * 1.4),
  tileMode: TileMode.mirror,
  stops: const [0, 0.2, 0.4, 0.6, 0.8, 1],
  colors: [
    for (final c in const [
      Color(0xFFFF5EA8),
      Color(0xFFFFD35E),
      Color(0xFF5EFFA8),
      Color(0xFF5ED3FF),
      Color(0xFFA85EFF),
      Color(0xFFFF5EA8),
    ])
      c.withValues(alpha: alpha),
  ],
);

/// Ilustración de estado vacío: tres cartas en abanico con destellos, un
/// mensaje y, si hace falta, un botón al centro.
class EmptyIllustration extends StatelessWidget {
  /// Crea la ilustración. [icon] va en la carta del medio.
  const EmptyIllustration({
    super.key,
    required this.icon,
    required this.title,
    this.hint,
    this.action,
  });

  /// Ícono de la carta central.
  final IconData icon;

  /// Mensaje principal.
  final String title;

  /// Apoyo bajo el mensaje.
  final String? hint;

  /// Botón central.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: SizedBox(
                width: 220,
                height: 150,
                child: CustomPaint(painter: _FanPainter(icon)),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
            if (hint != null) ...[
              const SizedBox(height: 4),
              Text(
                hint!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: AppColors.lavender,
                ),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

class _FanPainter extends CustomPainter {
  const _FanPainter(this.icon);

  final IconData icon;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.62);
    const w = 72.0;
    const h = 104.0;
    final specs = [(-0.32, 0.0, 0.5), (0.32, 0.0, 0.5), (0.0, -8.0, 1.0)];
    for (final (angle, lift, strength) in specs) {
      canvas.save();
      canvas.translate(center.dx, center.dy + lift);
      canvas.rotate(angle);
      final r = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: w, height: h),
        const Radius.circular(9),
      );
      canvas.drawRRect(
        r.shift(const Offset(0, 6)),
        Paint()
          ..color = AppColors.accent.withValues(alpha: 0.3 * strength)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
      );
      canvas.drawRRect(
        r,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(
                const Color(0xFF2B2447),
                AppColors.accent,
                strength * 0.55,
              )!,
              const Color(0xFF1A1530),
            ],
          ).createShader(r.outerRect),
      );
      canvas.drawRRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = gold.withValues(alpha: 0.4 + 0.5 * strength),
      );
      canvas.drawRRect(
        r.deflate(6),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = gold.withValues(alpha: 0.25),
      );
      canvas.restore();
    }
    final painter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: 34,
          color: AppColors.primaryStart,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      center + Offset(-painter.width / 2, -8 - painter.height / 2),
    );
    final spark = Paint()..color = AppColors.primaryStart;
    for (final (dx, dy, s) in [
      (-86.0, -52.0, 5.0),
      (92.0, -30.0, 4.0),
      (70.0, -66.0, 3.0),
      (-70.0, -12.0, 3.0),
    ]) {
      final c = Offset(size.width / 2 + dx, size.height / 2 + dy);
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy - s)
          ..lineTo(c.dx + s * 0.4, c.dy - s * 0.4)
          ..lineTo(c.dx + s, c.dy)
          ..lineTo(c.dx + s * 0.4, c.dy + s * 0.4)
          ..lineTo(c.dx, c.dy + s)
          ..lineTo(c.dx - s * 0.4, c.dy + s * 0.4)
          ..lineTo(c.dx - s, c.dy)
          ..lineTo(c.dx - s * 0.4, c.dy - s * 0.4)
          ..close(),
        spark,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FanPainter oldDelegate) =>
      oldDelegate.icon != icon;
}

/// Cupón con un talón a la izquierda separado por una línea de puntos y dos
/// muescas, como una entrada o un vale de juego.
class TicketCard extends StatefulWidget {
  /// Crea el cupón. [stub] va en el talón y [child] en el cuerpo.
  const TicketCard({
    super.key,
    required this.stub,
    required this.child,
    required this.accent,
    this.stubWidth = 128,
    this.height = 100,
  });

  /// Contenido del talón.
  final Widget stub;

  /// Contenido del cuerpo.
  final Widget child;

  /// Color del borde y del resplandor.
  final Color accent;

  /// Ancho del talón.
  final double stubWidth;

  /// Alto del cupón.
  final double height;

  @override
  State<TicketCard> createState() => _TicketCardState();
}

class _TicketCardState extends State<TicketCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: TouchHover(
      onActive: (value) => setState(() => _hovered = value),
      child: AnimatedSlide(
        duration: AppMotion.of(context, AppMotion.quick),
        offset: _hovered ? const Offset(0.004, -0.03) : Offset.zero,
        child: SizedBox(
          height: widget.height,
          child: CustomPaint(
            painter: _TicketPainter(widget.accent, widget.stubWidth, _hovered),
            child: Row(
              children: [
                SizedBox(width: widget.stubWidth, child: widget.stub),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                    child: widget.child,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _TicketPainter extends CustomPainter {
  const _TicketPainter(this.accent, this.stubWidth, this.hovered);

  final Color accent;
  final double stubWidth;
  final bool hovered;

  @override
  void paint(Canvas canvas, Size size) {
    final body = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(14),
    );
    final notches = Path()
      ..addOval(Rect.fromCircle(center: Offset(stubWidth, 0), radius: 10))
      ..addOval(
        Rect.fromCircle(center: Offset(stubWidth, size.height), radius: 10),
      );
    final path = Path.combine(
      PathOperation.difference,
      Path()..addRRect(body),
      notches,
    );
    if (hovered) {
      canvas.drawPath(
        path,
        Paint()
          ..color = accent.withValues(alpha: 0.45)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Color.lerp(const Color(0xFF2A2347), accent, 0.28)!,
            const Color(0xFF1B1730),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Color.lerp(
          const Color(0xFF4B3C7A),
          accent,
          hovered ? 0.9 : 0.45,
        )!,
    );
    final dash = Paint()
      ..color = gold.withValues(alpha: 0.5)
      ..strokeWidth = 1.5;
    for (var y = 16.0; y < size.height - 14; y += 9) {
      canvas.drawLine(Offset(stubWidth, y), Offset(stubWidth, y + 4), dash);
    }
  }

  @override
  bool shouldRepaint(covariant _TicketPainter oldDelegate) =>
      oldDelegate.hovered != hovered ||
      oldDelegate.accent != accent ||
      oldDelegate.stubWidth != stubWidth;
}

/// Anillo de progreso con degradado que se llena al aparecer, con [child] al
/// centro.
class RingGauge extends StatelessWidget {
  /// Crea el anillo con [fraction] entre 0 y 1.
  const RingGauge({
    super.key,
    required this.fraction,
    required this.child,
    this.size = 84,
  });

  /// Cuánto del anillo está lleno.
  final double fraction;

  /// Contenido del centro.
  final Widget child;

  /// Diámetro.
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: fraction.clamp(0, 1).toDouble()),
      duration: AppMotion.of(context, const Duration(milliseconds: 900)),
      curve: Curves.easeOutCubic,
      builder: (_, value, _) => CustomPaint(
        painter: _RingPainter(value),
        child: Center(child: child),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.value);

  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final arc = rect.deflate(6);
    canvas.drawArc(
      arc,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..color = AppColors.input,
    );
    if (value <= 0) return;
    canvas.drawArc(
      arc,
      -math.pi / 2,
      math.pi * 2 * value,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round
        ..shader = const SweepGradient(
          startAngle: 0,
          endAngle: math.pi * 2,
          colors: [AppColors.primaryStart, AppColors.primaryEnd],
          transform: GradientRotation(-math.pi / 2),
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.value != value;
}
