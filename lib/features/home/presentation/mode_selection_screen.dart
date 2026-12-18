import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../catalog/catalog_providers.dart';
import '../../catalog/domain/card_catalog.dart';
import '../../deck_builder/deck_providers.dart';
import '../../deck_builder/domain/saved_deck.dart';
import '../../match/presentation/match_controller.dart';
import '../../match/presentation/match_screen.dart';
import '../../versus/presentation/versus_screen.dart';

/// Elige contra quién jugar: el sistema, en dos niveles, o 1 vs 1 local
/// (RF-15, RF-16).
class ModeSelectionScreen extends ConsumerWidget {
  /// Crea la pantalla.
  const ModeSelectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider);
    final decks = ref.watch(savedDecksProvider).value ?? const <SavedDeck>[];
    final activeId = ref.watch(activeDeckIdProvider).value;
    SavedDeck? active;
    for (final deck in decks) {
      if (deck.id == activeId) active = deck;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Choose mode')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: catalog.when(
              loading: () => const CircularProgressIndicator(),
              error: (error, _) => Text(
                'Could not load the cards: $error',
                style: const TextStyle(color: Colors.redAccent),
              ),
              data: (catalog) {
                // Solo se juega con el mazo activo si cumple las reglas.
                final playable =
                    active != null && active.issuesIn(catalog).isEmpty
                    ? active
                    : null;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      playable == null
                          ? 'No active deck: you will play with a random '
                                'deck. Save one in the Deck Builder.'
                          : 'Active deck: ${playable.name} '
                                '(${playable.cardCount} cards, '
                                '${playable.initialEffectIn(catalog)!.name})',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 16),
                    _buildButtons(context, ref, catalog, playable),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildButtons(
    BuildContext context,
    WidgetRef ref,
    CardCatalog catalog,
    SavedDeck? activeDeck,
  ) {
    const padding = EdgeInsets.symmetric(horizontal: 32, vertical: 20);
    const textStyle = TextStyle(fontSize: 20);

    // Con mazo activo juegas con él; el rival lo arma el sistema según el
    // nivel elegido (RF-15).
    void playVsSystem(OpponentDifficulty difficulty) {
      ref
          .read(matchControllerProvider.notifier)
          .startMatch(
            catalog,
            difficulty: difficulty,
            humanDeck: activeDeck == null
                ? null
                : PlayerDeck(
                    cards: activeDeck.cardsIn(catalog),
                    initialEffect: activeDeck.initialEffectIn(catalog)!,
                  ),
          );
      Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const MatchScreen()));
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FilledButton.icon(
          icon: const Icon(Icons.smart_toy_outlined),
          label: const Text('Play vs System (Easy)'),
          style: FilledButton.styleFrom(padding: padding, textStyle: textStyle),
          onPressed: () => playVsSystem(OpponentDifficulty.easy),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          icon: const Icon(Icons.smart_toy_outlined),
          label: const Text('Play vs System (Normal)'),
          style: FilledButton.styleFrom(padding: padding, textStyle: textStyle),
          onPressed: () => playVsSystem(OpponentDifficulty.normal),
        ),
        const SizedBox(height: 16),
        // Dos tablets cercanas, sin internet (RF-16, CU-04). El mazo se
        // confirma en el lobby, después de conectarse.
        FilledButton.icon(
          icon: const Icon(Icons.people_outline),
          label: const Text('1 vs 1 Local'),
          style: FilledButton.styleFrom(padding: padding, textStyle: textStyle),
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const VersusScreen())),
        ),
      ],
    );
  }
}
