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

/// Apertura de un sobre: las cartas empiezan boca abajo y se dan vuelta al
/// tocarlas, con un brillo que depende de su Rarity (CU-11).
///
/// Las cartas ya están en la colección cuando se abre esta pantalla; al
/// final, "Add to collection" cierra el sobre.
class PackOpeningScreen extends ConsumerStatefulWidget {
  /// Crea la pantalla para las cartas [cardIds] del sobre.
  const PackOpeningScreen({super.key, required this.cardIds});

  /// Ids de las cartas del sobre, en el orden en que salieron.
  final List<String> cardIds;

  @override
  ConsumerState<PackOpeningScreen> createState() => _PackOpeningScreenState();
}

class _PackOpeningScreenState extends ConsumerState<PackOpeningScreen> {
  late final Set<int> _revealed = {};

  bool get _allRevealed => _revealed.length == widget.cardIds.length;

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final height = min(260.0, MediaQuery.sizeOf(context).height * 0.5);

    return PopScope(
      canPop: _allRevealed,
      child: Scaffold(
        backgroundColor: const Color(0xFF1B2636),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('Your new cards'),
        ),
        body: catalog.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(child: Text('Could not load cards: $error')),
          data: (catalog) => Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _allRevealed ? 'All cards revealed!' : 'Tap a card to flip it',
                    style: const TextStyle(fontSize: 18),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 16,
                    runSpacing: 16,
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
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _allRevealed
                        ? () => Navigator.of(context).pop()
                        : null,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(200, 48),
                    ),
                    child: const Text('Add to collection'),
                  ),
                ],
              ),
            ),
          ),
        ),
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
