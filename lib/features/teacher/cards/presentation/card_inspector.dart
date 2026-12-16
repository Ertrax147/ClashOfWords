import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:game_engine/game_engine.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_motion.dart';
import '../../../catalog/domain/card_catalog.dart';
import '../../../match/presentation/card_text.dart';
import '../../presentation/widgets/game_ui.dart';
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
                                    child: _Back(
                                      entry: widget.entry,
                                      accent: accent,
                                    ),
                                  )
                                : _Front(entry: widget.entry, accent: accent),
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
  const _Front({required this.entry, required this.accent});

  final CatalogEntry entry;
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
        entry.imageAsset,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const ColoredBox(
          color: AppColors.input,
          child: Center(child: Icon(Icons.style_outlined, size: 64)),
        ),
      ),
    ),
  );
}

class _Back extends StatelessWidget {
  const _Back({required this.entry, required this.accent});

  final CatalogEntry entry;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final card = entry.card;
    final facts = cardFacts(card);
    final abilities = cardAbilityLines(card);
    final description = entry.meta.description.trim();
    final translation = entry.meta.translation.trim();
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2C2450), Color(0xFF14102A)],
        ),
        border: Border.all(color: accent, width: 4),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: ClipRect(
          child: SingleChildScrollView(
            physics: const NeverScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  card.name,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: AppSpacing.sm,
                  children: [
                    TagChip(label: cardTypeLabel(card), color: gold),
                    TagChip(label: cardRarityLabel(card), color: accent),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                const GoldRule(),
                const SizedBox(height: AppSpacing.sm),
                for (final (label, value) in facts)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        Text(
                          label.toUpperCase(),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: gold,
                            letterSpacing: 1.4,
                          ),
                        ),
                        const Spacer(),
                        Text(value, style: theme.textTheme.titleSmall),
                      ],
                    ),
                  ),
                if (abilities.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'ABILITIES',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: gold,
                      letterSpacing: 1.4,
                    ),
                  ),
                  for (final line in abilities)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('◆ $line', style: theme.textTheme.bodyMedium),
                    ),
                ],
                if (description.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    description,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.lavender,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
                if (translation.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    translation,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.lavender,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
