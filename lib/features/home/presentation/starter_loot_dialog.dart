import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../catalog/catalog_providers.dart';
import '../../deck_builder/domain/saved_deck.dart';
import '../../shop/presentation/pack_opening_screen.dart';
import '../../shop/presentation/shop_dialog_frame.dart';

/// Abre "Starter Loot" con las cartas del [deck] recién entregado (RF-11).
Future<void> showStarterLootDialog(BuildContext context, SavedDeck deck) =>
    showAppDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => StarterLootDialog(deck: deck),
    );

/// Primer login: el mismo sobre a pantalla completa de la tienda, con las
/// cartas del mazo inicial. Se corta arrastrando la tira (o con "Open Chest"),
/// las cartas suben y se van pasando una a una, de la más común a la más
/// rara; "Skip" salta al resumen por Rarity y "Understood" cierra (RF-11).
class StarterLootDialog extends ConsumerWidget {
  /// Crea la ventana para el mazo [deck].
  const StarterLootDialog({super.key, required this.deck});

  /// Mazo inicial entregado.
  final SavedDeck deck;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider);
    final ids = <String>[
      for (final entry in deck.copies.entries)
        for (var i = 0; i < entry.value; i++) entry.key,
      ?deck.initialEffectId,
    ];
    return Dialog.fullscreen(
      backgroundColor: Colors.transparent,
      child: catalog.hasValue
          ? PackOpeningView(
              key: const ValueKey('loot-cards'),
              cardIds: ids,
              heading: 'Starter Loot',
              doneLabel: 'Understood',
              skipLabel: 'Skip',
              openButtonLabel: 'Open Chest',
              onDone: () => Navigator.of(context).pop(),
            )
          : const Center(child: CircularProgressIndicator()),
    );
  }
}
