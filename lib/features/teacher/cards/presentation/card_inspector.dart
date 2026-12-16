import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:game_engine/game_engine.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_motion.dart';
import '../../../../core/widgets/card_back.dart';
import '../../../catalog/domain/card_catalog.dart';
import '../../presentation/widgets/teacher_widgets.dart';

/// Abre la carta [entry] agrandada al centro, con el fondo borroso, como el
/// visor de cartas de un juego: un clic la da vuelta para ver el reverso con
/// sus datos y sus habilidades. Se cierra con un clic afuera o con Esc.
Future<void> showCardInspector(BuildContext context, CatalogEntry entry) {
  final reduced = AppMotion.reduced(context);
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close card',
    barrierColor: Colors.black.withValues(alpha: 0.35),
    transitionDuration: reduced ? Duration.zero : AppMotion.enter,
    pageBuilder: (_, _, _) => _CardInspector(entry: entry),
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
  const _CardInspector({required this.entry});

  final CatalogEntry entry;

  @override
  State<_CardInspector> createState() => _CardInspectorState();
}

class _CardInspectorState extends State<_CardInspector> {
  bool _flipped = false;

  Rarity? get _rarity => switch (widget.entry.card) {
    Creature(:final rarity) => rarity,
    Item(:final rarity) => rarity,
    Effect(:final rarity) => rarity,
    InitialEffect() => null,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rarity = _rarity;
    final accent = rarity == null ? Colors.amberAccent : rarityColor(rarity);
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
                                : _Front(
                                    asset: widget.entry.imageAsset,
                                    accent: accent,
                                  ),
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
