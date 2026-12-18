import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../shop/presentation/shop_dialog_frame.dart';

/// Abre la ventana "Game Rules".
Future<void> showGameRulesDialog(BuildContext context) => showAppDialog<void>(
  context: context,
  builder: (_) => const GameRulesDialog(),
);

/// Las cuatro reglas del juego, en tarjetas numeradas.
///
/// Los textos salen de las reglas del motor (`packages/game_engine`): tamaño
/// del mazo, revelar Creatures, orden de Rarity y Power, Tie por Class, pilas
/// y fin de la partida.
class GameRulesDialog extends StatelessWidget {
  /// Crea la ventana.
  const GameRulesDialog({super.key});

  static const _minCardWidth = 240.0;

  static const _rules = <(String, String)>[
    (
      'Build your deck',
      'Pick 20 to 25 cards and 1 Initial Effect. You can use up to 3 copies '
          'of the same card.',
    ),
    (
      'Reveal and play',
      'Both players reveal cards until a Creature shows up. Items and Effects '
          'go to your hand: play them before the Clash.',
    ),
    (
      'Clash rules',
      'Higher Rarity wins. With the same Rarity, higher Power wins, but if '
          'both Creatures share a Class it is a Tie. The loser goes to the '
          "winner's Trophy Stack. When a Deck runs out, the most trophies "
          'wins.',
    ),
    (
      'Learn the words',
      'Press and hold any card to see it bigger and read its ability.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return ShopDialogFrame(
      icon: Icons.menu_book,
      iconColor: AppColors.lavender,
      title: 'Game Rules',
      maxWidth: 640,
      // Dos columnas parejas cuando caben; si no, una sola.
      child: LayoutBuilder(
        builder: (context, constraints) {
          const gap = AppSpacing.md;
          final columns = constraints.maxWidth >= 2 * _minCardWidth + gap
              ? 2
              : 1;
          final cards = [
            for (var i = 0; i < _rules.length; i++)
              _RuleCard(number: i + 1, title: _rules[i].$1, text: _rules[i].$2),
          ];
          // Cada fila mide lo de su tarjeta más alta, para que queden parejas.
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < cards.length; i += columns) ...[
                if (i > 0) const SizedBox(height: gap),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var c = i; c < i + columns; c++) ...[
                        if (c > i) const SizedBox(width: gap),
                        Expanded(
                          child: c < cards.length
                              ? cards[c]
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _RuleCard extends StatelessWidget {
  const _RuleCard({
    required this.number,
    required this.title,
    required this.text,
  });

  final int number;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.input,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: AppColors.panelBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [AppColors.primaryStart, AppColors.primaryEnd],
              ),
            ),
            child: Text(
              '$number',
              style: theme.textTheme.titleMedium?.copyWith(
                color: AppColors.onPrimary,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  text,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.lavender,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
