import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/widgets/app_panel.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../catalog/catalog_providers.dart';
import '../../deck_builder/domain/saved_deck.dart';
import '../../match/presentation/widgets/card_view.dart';
import '../../shop/presentation/shop_dialog_frame.dart';

/// Abre "Starter Loot" con las cartas del [deck] recién entregado (RF-11).
Future<void> showStarterLootDialog(BuildContext context, SavedDeck deck) =>
    showAppDialog<void>(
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
    // Al abrir el cofre, la tarjeta angosta se funde en la ventana ancha.
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.standard),
      switchInCurve: AppMotion.enterCurve,
      switchOutCurve: AppMotion.exitCurve,
      child: _opened
          ? ShopDialogFrame(
              key: const ValueKey('loot-cards'),
              icon: Icons.card_giftcard,
              iconColor: AppColors.gift,
              title: 'Starter Loot',
              maxWidth: 720,
              child: _cards(context),
            )
          : _chest(context),
    );
  }

  /// Primer paso: una tarjeta angosta con el cofre.
  Widget _chest(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      key: const ValueKey('loot-chest'),
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(AppSpacing.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: AppPanel(
          padding: const EdgeInsets.all(AppSpacing.xl),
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
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Starter Loot',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Open the chest to get your first cards.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.lavender,
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                _LootPack(count: _cardCount),
                const SizedBox(height: AppSpacing.xl),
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
        const SizedBox(height: AppSpacing.md),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.5,
          ),
          child: SingleChildScrollView(
            child: _CardReveal(
              children: [
                for (final card in cards)
                  CardView(card: card, catalog: catalog, height: height),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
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
        borderRadius: BorderRadius.circular(AppRadius.control),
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

/// Muestra las cartas una tras otra: cada una se funde y crece un poco
/// (300 ms), con 25 ms de diferencia entre una y la siguiente. Es un solo
/// momento de entrada, pensado para no hacer esperar: se puede tocar
/// "Understood" en cualquier momento.
class _CardReveal extends StatefulWidget {
  const _CardReveal({required this.children});

  final List<Widget> children;

  @override
  State<_CardReveal> createState() => _CardRevealState();
}

class _CardRevealState extends State<_CardReveal>
    with SingleTickerProviderStateMixin {
  static const _stepMs = 25;
  static const _eachMs = 300;

  late final AnimationController _controller;
  late final List<CurvedAnimation> _curves;

  @override
  void initState() {
    super.initState();
    final count = widget.children.length;
    final total = _stepMs * count + _eachMs;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: total),
    );
    _curves = [
      for (var i = 0; i < count; i++)
        CurvedAnimation(
          parent: _controller,
          curve: Interval(
            i * _stepMs / total,
            (i * _stepMs + _eachMs) / total,
            curve: AppMotion.enterCurve,
          ),
        ),
    ];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _controller.value = 1;
    } else if (!_controller.isAnimating && _controller.value == 0) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    for (final curve in _curves) {
      curve.dispose();
    }
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          FadeTransition(
            opacity: _curves[i],
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.9, end: 1).animate(_curves[i]),
              child: widget.children[i],
            ),
          ),
      ],
    );
  }
}
