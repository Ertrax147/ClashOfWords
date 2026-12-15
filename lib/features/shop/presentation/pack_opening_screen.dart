import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../catalog/catalog_providers.dart';
import '../../catalog/domain/card_catalog.dart';
import '../../match/presentation/widgets/card_view.dart';

/// Color del brillo de una carta según su [Rarity]; `null` si no tiene.
Color? rarityGlow(Rarity? rarity) => switch (rarity) {
  Rarity.common || null => null,
  Rarity.uncommon => Colors.lightGreenAccent,
  Rarity.rare => Colors.lightBlueAccent,
  Rarity.epic => Colors.purpleAccent,
  Rarity.legendary => Colors.amberAccent,
};

Rarity? _rarityOf(GameCard card) => switch (card) {
  Creature(:final rarity) => rarity,
  Item(:final rarity) => rarity,
  Effect(:final rarity) => rarity,
  InitialEffect() => null,
};

String _capitalized(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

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
              color: _allRevealed ? Colors.lightGreenAccent : Colors.white70,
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
            if (widget.error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  widget.error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.redAccent),
                ),
              ),
            if (widget.onBuyAnother != null)
              FilledButton(
                onPressed: widget.onBuyAnother,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF7E3FD6),
                  minimumSize: const Size(double.infinity, 56),
                  textStyle: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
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

class _FlipCard extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final rarity = _rarityOf(card);
    final glow = rarityGlow(rarity);
    final width = height * cardAspectRatio;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: revealed ? null : onTap,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: revealed ? 1 : 0),
            duration: const Duration(milliseconds: 500),
            builder: (context, value, _) {
              final showFront = value >= 0.5;
              // Gira hasta de canto y vuelve a abrirse mostrando la cara.
              final angle = showFront ? (1 - value) * pi : value * pi;
              return Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.001)
                  ..rotateY(angle),
                child: Container(
                  width: width,
                  height: height,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(height * 0.04),
                    boxShadow: [
                      if (showFront && glow != null)
                        BoxShadow(
                          color: glow.withValues(alpha: 0.9),
                          blurRadius: rarity == Rarity.legendary ? 36 : 22,
                          spreadRadius: rarity == Rarity.legendary ? 6 : 2,
                        ),
                    ],
                  ),
                  child: showFront
                      ? CardView(card: card, catalog: catalog, height: height)
                      : _CardBack(height: height),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 24,
          child: revealed
              ? Text(
                  rarity == null ? 'Initial Effect' : _capitalized(rarity.name),
                  style: TextStyle(color: glow ?? Colors.white70),
                )
              : null,
        ),
      ],
    );
  }
}

class _CardBack extends StatelessWidget {
  const _CardBack({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF3949AB),
        borderRadius: BorderRadius.circular(height * 0.04),
        border: Border.all(color: Colors.white70, width: 3),
      ),
      child: Center(
        child: Icon(Icons.help_outline, size: height * 0.3, color: Colors.white),
      ),
    );
  }
}
