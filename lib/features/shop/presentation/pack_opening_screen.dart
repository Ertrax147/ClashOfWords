import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../catalog/catalog_providers.dart';
import '../../catalog/domain/card_catalog.dart';
import 'reveal_widgets.dart';

export 'reveal_widgets.dart' show rarityGlow;

/// Apertura de un sobre dentro de la ventana de la tienda: las cartas
/// empiezan boca abajo y se dan vuelta al tocarlas, con un brillo que
/// depende de su Rarity (CU-11). Cuando se dieron vuelta todas, muestra el
/// resultado y los botones.
///
/// Las cartas ya están en la colección cuando se muestra esta vista.
class PackOpeningView extends ConsumerStatefulWidget {
  /// Crea la vista para las cartas [cardIds] del sobre. Sin [onBuyAnother]
  /// no muestra el botón de comprar otro sobre.
  const PackOpeningView({
    super.key,
    required this.cardIds,
    required this.onDone,
    this.onBuyAnother,
    this.error,
  });

  /// Ids de las cartas del sobre, en el orden en que salieron.
  final List<String> cardIds;

  /// Acción de "Done & Return to Deck".
  final VoidCallback onDone;

  /// Acción de "Buy Another Pack", o `null` si no se puede.
  final VoidCallback? onBuyAnother;

  /// Mensaje de error de la última compra, si falló.
  final String? error;

  @override
  ConsumerState<PackOpeningView> createState() => _PackOpeningViewState();
}

class _PackOpeningViewState extends ConsumerState<PackOpeningView> {
  final Set<int> _revealed = {};

  bool get _allRevealed => _revealed.length == widget.cardIds.length;

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final height = min(220.0, MediaQuery.sizeOf(context).height * 0.4);

    return catalog.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Text('Could not load cards: $error'),
      data: (catalog) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _allRevealed
                ? '\u{1F389} PACK OPENED SUCCESSFULLY!'
                : 'Tap a card to flip it',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: _allRevealed ? AppColors.success : AppColors.lavender,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              for (var i = 0; i < widget.cardIds.length; i++)
                _FlipCard(
                  key: ValueKey('pack-card-$i'),
                  card: catalog.byId(widget.cardIds[i])!.card,
                  catalog: catalog,
                  height: height,
                  revealed: _revealed.contains(i),
                  onTap: () => setState(() => _revealed.add(i)),
                ),
            ],
          ),
          if (_allRevealed) ...[
            const SizedBox(height: 16),
            RaritySummary(
              cards: [
                for (final id in widget.cardIds) catalog.byId(id)!.card,
              ],
            ),
            const SizedBox(height: 16),
            if (widget.error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  widget.error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.error),
                ),
              ),
            if (widget.onBuyAnother != null)
              GradientButton(
                onPressed: widget.onBuyAnother,
                style: GradientButtonStyle.secondary,
                child: const Text('Buy Another Pack'),
              ),
            TextButton(
              onPressed: widget.onDone,
              child: const Text('Done & Return to Deck'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Una carta del sobre: boca abajo hasta que se toca; entonces gira y
/// destella con el color de su Rarity (560 ms).
class _FlipCard extends StatefulWidget {
  const _FlipCard({
    super.key,
    required this.card,
    required this.catalog,
    required this.height,
    required this.revealed,
    required this.onTap,
  });

  final GameCard card;
  final CardCatalog catalog;
  final double height;
  final bool revealed;
  final VoidCallback onTap;

  @override
  State<_FlipCard> createState() => _FlipCardState();
}

class _FlipCardState extends State<_FlipCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_FlipCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revealed != widget.revealed) _sync();
  }

  void _sync() {
    if (!widget.revealed) return;
    if (AppMotion.reduced(context)) {
      _controller.value = 1;
    } else if (_controller.value == 0) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: !widget.revealed,
      label: widget.revealed
          ? '${widget.card.name}, ${rarityLabel(widget.card)}'
          : 'Face-down card, tap to flip',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: widget.revealed ? null : widget.onTap,
        child: FlipRevealCard(
          animation: _controller,
          card: widget.card,
          catalog: widget.catalog,
          height: widget.height,
        ),
      ),
    );
  }
}
