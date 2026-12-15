import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_panel.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../catalog/catalog_providers.dart';
import '../../deck_builder/domain/saved_deck.dart';
import '../../match/presentation/widgets/card_view.dart';
import '../../shop/presentation/shop_dialog_frame.dart';

/// Abre "Starter Loot" con las cartas del [deck] recién entregado (RF-11).
Future<void> showStarterLootDialog(BuildContext context, SavedDeck deck) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => StarterLootDialog(deck: deck),
    );

/// Primer login: un cofre ("Open Chest") y, al abrirlo, las 22 cartas del
/// mazo inicial con el botón "Understood".
class StarterLootDialog extends ConsumerStatefulWidget {
  /// Crea la ventana para el mazo [deck].
  const StarterLootDialog({super.key, required this.deck});

  /// Mazo inicial entregado.
  final SavedDeck deck;

  @override
  ConsumerState<StarterLootDialog> createState() => _StarterLootDialogState();
}

class _StarterLootDialogState extends ConsumerState<StarterLootDialog> {
  bool _opened = false;

  /// Cartas del mazo inicial: las copias más el Initial Effect.
  int get _cardCount =>
      widget.deck.copies.values.fold(0, (a, b) => a + b) +
      (widget.deck.initialEffectId == null ? 0 : 1);

  @override
  Widget build(BuildContext context) {
    if (_opened) {
      return ShopDialogFrame(
        icon: Icons.card_giftcard,
        iconColor: AppColors.gift,
        title: 'Starter Loot',
        maxWidth: 720,
        child: _cards(context),
      );
    }
    // Primer paso: una tarjeta angosta con el cofre.
    final theme = Theme.of(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: AppPanel(
          padding: const EdgeInsets.all(24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: AppColors.gift.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.card_giftcard,
                      size: 34,
                      color: AppColors.gift,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Starter Loot',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  'Open the chest to get your first cards.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.lavender,
                  ),
                ),
                const SizedBox(height: 20),
                _LootPack(count: _cardCount),
                const SizedBox(height: 24),
                GradientButton(
                  onPressed: () => setState(() => _opened = true),
                  child: const Text('Open Chest'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _cards(BuildContext context) {
    final catalog = ref.watch(catalogProvider).value;
    if (catalog == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final cards = <GameCard>[];
    for (final entry in widget.deck.copies.entries) {
      final card = catalog.byId(entry.key)?.card;
      if (card == null) continue;
      for (var i = 0; i < entry.value; i++) {
        cards.add(card);
      }
    }
    final initial = widget.deck.initialEffectIn(catalog);
    if (initial != null) cards.add(initial);

    final height = MediaQuery.sizeOf(context).height < 600 ? 110.0 : 140.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'You got ${cards.length} cards!',
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(color: AppColors.success),
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.5,
          ),
          child: SingleChildScrollView(
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final card in cards)
                  CardView(card: card, catalog: catalog, height: height),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        GradientButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Understood'),
        ),
      ],
    );
  }
}

/// Mini panel con el sobre provisional y cuántas cartas trae.
class _LootPack extends StatelessWidget {
  const _LootPack({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.input,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.panelBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 72,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.accent, AppColors.magenta],
              ),
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(
                  color: AppColors.accent.withValues(alpha: 0.5),
                  blurRadius: 14,
                ),
              ],
            ),
            child: const Icon(Icons.style, color: AppColors.textPrimary),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Starter pack',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  '$count Cards',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(color: AppColors.orange),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
