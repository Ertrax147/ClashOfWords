import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../../core/theme/app_colors.dart';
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

  @override
  Widget build(BuildContext context) {
    return ShopDialogFrame(
      icon: Icons.card_giftcard,
      iconColor: AppColors.gift,
      title: 'Starter Loot',
      maxWidth: 720,
      child: _opened ? _cards(context) : _chest(context),
    );
  }

  Widget _chest(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Open the chest to get your first cards.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.lavender),
        ),
        const SizedBox(height: 16),
        // Cofre provisional, hasta tener la ilustración.
        Center(
          child: Container(
            width: 140,
            height: 120,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.primaryStart, AppColors.primaryEnd],
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primaryEnd.withValues(alpha: 0.5),
                  blurRadius: 24,
                ),
              ],
            ),
            child: const Icon(
              Icons.inventory_2,
              size: 64,
              color: AppColors.onPrimary,
            ),
          ),
        ),
        const SizedBox(height: 20),
        GradientButton(
          onPressed: () => setState(() => _opened = true),
          child: const Text('Open Chest'),
        ),
      ],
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
