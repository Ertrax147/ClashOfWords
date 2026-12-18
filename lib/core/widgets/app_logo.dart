import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Logo provisional del juego: cuadrado redondeado morado con una espada
/// blanca de líneas, "Clash of" naranjo, "Words" blanco y el lema.
///
/// Es un placeholder dibujado en código hasta tener el logo definitivo.
class AppLogo extends StatelessWidget {
  /// Crea el logo. [size] es el lado del cuadrado.
  const AppLogo({super.key, this.size = 96, this.showTagline = true});

  /// Lado del cuadrado morado.
  final double size;

  /// Si se muestra "LEARN · BATTLE · MASTER" debajo del nombre.
  final bool showTagline;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: 'Clash of Words logo',
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: AppColors.accent,
              borderRadius: BorderRadius.circular(size * 0.26),
              boxShadow: [
                BoxShadow(
                  color: AppColors.accent.withValues(alpha: 0.5),
                  blurRadius: 24,
                ),
              ],
            ),
            child: CustomPaint(painter: _SwordPainter()),
          ),
        ),
        const SizedBox(height: 12),
        Text.rich(
          const TextSpan(
            children: [
              TextSpan(
                text: 'Clash of ',
                style: TextStyle(color: AppColors.orange),
              ),
              TextSpan(
                text: 'Words',
                style: TextStyle(color: AppColors.textPrimary),
              ),
            ],
          ),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        if (showTagline) ...[
          const SizedBox(height: 4),
          Text(
            'LEARN · BATTLE · MASTER',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.lavender,
              letterSpacing: 1.5,
            ),
          ),
        ],
      ],
    );
  }
}

/// Espada blanca en línea, en diagonal.
class _SwordPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.06
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final w = size.width;
    final h = size.height;
    canvas.save();
    canvas.translate(w / 2, h / 2);
    canvas.rotate(0.785398); // 45°
    // Hoja con punta.
    final blade = Path()
      ..moveTo(-w * 0.05, w * 0.12)
      ..lineTo(-w * 0.05, -w * 0.26)
      ..lineTo(0, -w * 0.34)
      ..lineTo(w * 0.05, -w * 0.26)
      ..lineTo(w * 0.05, w * 0.12);
    canvas.drawPath(blade, paint);
    // Guarda, empuñadura y pomo.
    canvas.drawLine(
      Offset(-w * 0.17, w * 0.12),
      Offset(w * 0.17, w * 0.12),
      paint,
    );
    canvas.drawLine(Offset(0, w * 0.12), Offset(0, w * 0.27), paint);
    canvas.drawCircle(Offset(0, w * 0.31), w * 0.035, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
