import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/card_back.dart';

/// Sobre sellado: un envoltorio de aluminio con el dorso oficial de las
/// cartas al frente, bordes aserrados arriba y abajo y un brillo que lo
/// recorre. [shine] va de 0 a 1 y mueve el reflejo.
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
    final crimp = height * 0.07;
    return SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          boxShadow: [
            BoxShadow(color: glow.withValues(alpha: 0.45), blurRadius: 26),
            const BoxShadow(
              color: Colors.black54,
              blurRadius: 10,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: ClipPath(
          clipper: _CrimpClipper(crimp),
          child: Stack(
            fit: StackFit.expand,
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFFFFE08A),
                      Color(0xFFD9A441),
                      Color(0xFFFFF0B8),
                      Color(0xFFB9852A),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  width * 0.07,
                  crimp * 1.5,
                  width * 0.07,
                  crimp * 1.5,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.asset(cardBackAsset, fit: BoxFit.cover),
                ),
              ),
              // Reflejo diagonal que se mueve.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment(-1.6 + shine * 3.2, -1),
                    end: Alignment(-0.6 + shine * 3.2, 1),
                    colors: [
                      Colors.white.withValues(alpha: 0),
                      Colors.white.withValues(alpha: 0.38),
                      Colors.white.withValues(alpha: 0),
                    ],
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

/// Recorta el sobre con los bordes aserrados de arriba y de abajo.
class _CrimpClipper extends CustomClipper<Path> {
  const _CrimpClipper(this.depth);

  final double depth;

  @override
  Path getClip(Size size) {
    final teeth = max(8, (size.width / (depth * 0.9)).round());
    final step = size.width / teeth;
    final path = Path()..moveTo(0, depth);
    for (var i = 0; i < teeth; i++) {
      path
        ..lineTo(i * step + step / 2, 0)
        ..lineTo((i + 1) * step, depth);
    }
    path.lineTo(size.width, size.height - depth);
    for (var i = teeth; i > 0; i--) {
      path
        ..lineTo(i * step - step / 2, size.height)
        ..lineTo((i - 1) * step, size.height - depth);
    }
    return path..close();
  }

  @override
  bool shouldReclip(_CrimpClipper oldClipper) => oldClipper.depth != depth;
}

/// Rayos de luz que giran detrás de algo y se desvanecen hacia afuera.
class RaysPainter extends CustomPainter {
  /// Crea los rayos de [color] con la [rotation] (en radianes) y la
  /// [intensity] de 0 a 1.
  const RaysPainter({
    required this.color,
    required this.rotation,
    required this.intensity,
    this.count = 14,
  });

  /// Color de los rayos.
  final Color color;

  /// Giro actual, en radianes.
  final double rotation;

  /// Qué tan visibles son, de 0 a 1.
  final double intensity;

  /// Cantidad de rayos.
  final int count;

  @override
  void paint(Canvas canvas, Size size) {
    if (intensity <= 0) return;
    final center = size.center(Offset.zero);
    final radius = size.longestSide / 2;
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: 0.75 * intensity),
          color.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    final wedge = pi / count;
    for (var i = 0; i < count; i++) {
      final a = rotation + i * 2 * pi / count;
      canvas.drawPath(
        Path()
          ..moveTo(center.dx, center.dy)
          ..arcTo(
            Rect.fromCircle(center: center, radius: radius),
            a - wedge / 2,
            wedge,
            false,
          )
          ..close(),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(RaysPainter old) =>
      old.rotation != rotation ||
      old.intensity != intensity ||
      old.color != color;
}

/// Chispas que salen disparadas desde el centro con un anillo de luz.
///
/// [progress] va de 0 (recién estalla) a 1 (ya se apagó). Las chispas son las
/// mismas en cada cuadro: salen de un generador con semilla fija.
class BurstPainter extends CustomPainter {
  /// Crea el estallido de [color] con su [progress] y el [radius] máximo.
  BurstPainter({
    required this.progress,
    required this.color,
    required this.radius,
    this.sparks = 44,
  });

  /// Avance, de 0 a 1.
  final double progress;

  /// Color dominante de las chispas.
  final Color color;

  /// Hasta dónde llegan las chispas más rápidas.
  final double radius;

  /// Cantidad de chispas.
  final int sparks;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final center = size.center(Offset.zero);
    final eased = Curves.easeOutCubic.transform(progress);
    final fade = 1 - progress;
    // Anillo de luz.
    canvas.drawCircle(
      center,
      radius * 0.2 + radius * 0.9 * eased,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 + 8 * fade
        ..color = Colors.white.withValues(alpha: 0.8 * fade),
    );
    final random = Random(11);
    for (var i = 0; i < sparks; i++) {
      final angle = random.nextDouble() * 2 * pi;
      final speed = 0.35 + random.nextDouble() * 0.65;
      final length = radius * speed * eased;
      final position = center + Offset(cos(angle), sin(angle)) * length;
      final tint = i.isEven ? color : Color.lerp(color, Colors.white, 0.7)!;
      final dot = 1.5 + random.nextDouble() * 3.5;
      // Cada chispa deja una estela corta.
      final tail = center + Offset(cos(angle), sin(angle)) * (length * 0.8);
      canvas
        ..drawLine(
          tail,
          position,
          Paint()
            ..strokeWidth = dot
            ..strokeCap = StrokeCap.round
            ..color = tint.withValues(alpha: 0.7 * fade),
        )
        ..drawCircle(
          position,
          dot,
          Paint()..color = tint.withValues(alpha: fade),
        );
    }
  }

  @override
  bool shouldRepaint(BurstPainter old) =>
      old.progress != progress || old.color != color;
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
