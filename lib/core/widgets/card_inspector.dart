import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_motion.dart';
import 'card_back.dart';

/// Abre la carta de la imagen [asset] agrandada al centro, con el fondo
/// borroso, como el visor de cartas de un juego: un clic la da vuelta para ver
/// el dorso oficial. Se cierra con un clic afuera o con Esc.
///
/// [accent] es el color del borde y del brillo (el de su Rarity). Lo usan el
/// panel del profesor y el catálogo, la colección y las partidas del alumno.
Future<void> showCardViewer(
  BuildContext context, {
  required String asset,
  required Color accent,
}) {
  final reduced = AppMotion.reduced(context);
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close card',
    barrierColor: Colors.black.withValues(alpha: 0.35),
    transitionDuration: reduced ? Duration.zero : AppMotion.enter,
    pageBuilder: (_, _, _) => _CardInspector(asset: asset, accent: accent),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return AnimatedBuilder(
        animation: curved,
        builder: (_, _) => BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: 10 * curved.value,
            sigmaY: 10 * curved.value,
          ),
          child: FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.85, end: 1).animate(curved),
              child: child,
            ),
          ),
        ),
      );
    },
  );
}

class _CardInspector extends StatefulWidget {
  const _CardInspector({required this.asset, required this.accent});

  final String asset;
  final Color accent;

  @override
  State<_CardInspector> createState() => _CardInspectorState();
}

class _CardInspectorState extends State<_CardInspector> {
  bool _flipped = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = widget.accent;
    final size = MediaQuery.sizeOf(context);
    final height = math.min(size.height - 120, 580.0);
    final width = height * 500 / 707;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
      },
      child: Focus(
        autofocus: true,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: () => setState(() => _flipped = !_flipped),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: _flipped ? 1 : 0),
                    duration: AppMotion.of(
                      context,
                      const Duration(milliseconds: 520),
                    ),
                    curve: Curves.easeInOutCubic,
                    builder: (context, value, _) {
                      final angle = value * math.pi;
                      final showBack = value > 0.5;
                      return Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.0012)
                          ..rotateY(angle),
                        child: SizedBox(
                          width: width,
                          height: height,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              boxShadow: [
                                BoxShadow(
                                  color: accent.withValues(alpha: 0.55),
                                  blurRadius: 48,
                                ),
                              ],
                            ),
                            child: showBack
                                ? Transform(
                                    alignment: Alignment.center,
                                    transform: Matrix4.rotationY(math.pi),
                                    child: _Front(
                                      asset: cardBackAsset,
                                      accent: accent,
                                    ),
                                  )
                                : _Front(asset: widget.asset, accent: accent),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Click the card to flip it · Esc to close',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.textPrimary,
                  shadows: const [Shadow(blurRadius: 6)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Front extends StatelessWidget {
  const _Front({required this.asset, required this.accent});

  /// Imagen de la cara: el arte de la carta o el dorso oficial.
  final String asset;
  final Color accent;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: accent, width: 4),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Image.asset(
        asset,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const ColoredBox(
          color: AppColors.input,
          child: Center(child: Icon(Icons.style_outlined, size: 64)),
        ),
      ),
    ),
  );
}
