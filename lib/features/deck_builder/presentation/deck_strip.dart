import 'package:flutter/material.dart';
import 'package:game_engine/game_engine.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/rarity_colors.dart';
import '../../../core/widgets/touch_hover.dart';
import '../../catalog/domain/card_catalog.dart';
import '../../match/presentation/widgets/card_view.dart';

/// Cartas del mazo con sus copias, para la tira de abajo.
typedef DeckStripEntry = ({GameCard card, int copies});

/// Tira con las cartas del mazo, una al lado de otra, como la mano de un
/// juego: cada carta con su borde del color de su Rarity y un contador
/// "×2". Al agregar una carta aparece con un pequeño rebote; un toque quita
/// una copia.
class DeckStrip extends StatelessWidget {
  /// Crea la tira con las [entries] del mazo.
  const DeckStrip({
    super.key,
    required this.entries,
    required this.catalog,
    required this.onRemove,
  });

  /// Cartas del mazo, ordenadas.
  final List<DeckStripEntry> entries;

  /// Catálogo con las imágenes.
  final CardCatalog catalog;

  /// Quita una copia de la carta tocada.
  final ValueChanged<GameCard> onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: 124,
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.sm,
        AppSpacing.md,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.panelBorder),
      ),
      child: entries.isEmpty
          ? Center(
              child: Text(
                'Your deck appears here, card by card.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.lavender,
                ),
              ),
            )
          : ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: entries.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
              itemBuilder: (context, index) {
                final entry = entries[index];
                return _StripCard(
                  key: ValueKey('deck-strip-${entry.card.id}'),
                  entry: entry,
                  imageAsset: catalog.imageOf(entry.card),
                  onTap: () => onRemove(entry.card),
                );
              },
            ),
    );
  }
}

class _StripCard extends StatefulWidget {
  const _StripCard({
    super.key,
    required this.entry,
    required this.imageAsset,
    required this.onTap,
  });

  final DeckStripEntry entry;
  final String imageAsset;
  final VoidCallback onTap;

  @override
  State<_StripCard> createState() => _StripCardState();
}

class _StripCardState extends State<_StripCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final card = widget.entry.card;
    final copies = widget.entry.copies;
    final accent = accentOfCard(card);
    final theme = Theme.of(context);
    const height = 100.0;
    const width = height * cardAspectRatio;
    return Semantics(
      button: true,
      label: '${card.name}, $copies in the deck. Tap to remove one',
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        // Con el dedo sube mientras se toca.
        child: TouchHover(
          onActive: (value) => setState(() => _hovered = value),
          child: GestureDetector(
            onTap: widget.onTap,
            // Aparece con un rebote al entrar al mazo.
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.4, end: 1),
              duration: AppMotion.of(
                context,
                const Duration(milliseconds: 380),
              ),
              curve: Curves.easeOutBack,
              builder: (context, scale, child) =>
                  Transform.scale(scale: scale, child: child),
              child: AnimatedSlide(
                duration: AppMotion.of(context, AppMotion.quick),
                offset: _hovered ? const Offset(0, -0.08) : Offset.zero,
                child: SizedBox(
                  width: width,
                  height: height,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: accent, width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: accent.withValues(
                                alpha: _hovered ? 0.6 : 0.25,
                              ),
                              blurRadius: _hovered ? 14 : 6,
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: Image.asset(
                            widget.imageAsset,
                            width: width,
                            height: height,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      if (copies > 1)
                        Positioned(
                          right: -6,
                          bottom: -6,
                          child: AnimatedSwitcher(
                            duration: AppMotion.of(context, AppMotion.quick),
                            transitionBuilder: (child, animation) =>
                                ScaleTransition(scale: animation, child: child),
                            child: Container(
                              key: ValueKey(copies),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    AppColors.primaryStart,
                                    AppColors.primaryEnd,
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.pill,
                                ),
                                border: Border.all(
                                  color: AppColors.backgroundBottom,
                                  width: 2,
                                ),
                              ),
                              child: Text(
                                '×$copies',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: AppColors.onPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
