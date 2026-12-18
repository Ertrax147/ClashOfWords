import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../../core/layout/screen_size.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/widgets/fading_scroll_row.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/filter_dropdown.dart';
import '../../../core/theme/rarity_colors.dart';
import '../../../core/widgets/game_widgets.dart';
import '../../match/presentation/widgets/card_detail.dart';
import '../../match/presentation/widgets/card_view.dart';
import '../catalog_providers.dart';
import '../domain/card_catalog.dart';

enum _CardType {
  creature('Creatures'),
  item('Items'),
  effect('Effects'),
  initialEffect('Initial Effects');

  const _CardType(this.label);

  final String label;

  bool matches(GameCard card) => switch (card) {
    Creature() => this == creature,
    Item() => this == item,
    Effect() => this == effect,
    InitialEffect() => this == initialEffect,
  };
}

Rarity? _rarityOf(GameCard card) => switch (card) {
  Creature(:final rarity) => rarity,
  Item(:final rarity) => rarity,
  Effect(:final rarity) => rarity,
  InitialEffect() => null,
};

bool _hasClass(GameCard card, CardClass cardClass) => switch (card) {
  Creature(cardClass: final own) => own == cardClass,
  Item(:final classes) => classes.contains(cardClass),
  _ => false,
};

String _capitalized(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

/// Visor de solo lectura de todas las cartas del catálogo (RF-02, RF-05).
///
/// Se puede buscar por nombre y filtrar por tipo, Class y Rarity; tocar una
/// carta abre su vista ampliada.
class CatalogScreen extends ConsumerStatefulWidget {
  /// Crea la pantalla.
  const CatalogScreen({super.key});

  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  _CardType? _type;
  CardClass? _class;
  Rarity? _rarity;
  String _query = '';

  bool _passesFilters(GameCard card) {
    if (_type != null && !_type!.matches(card)) return false;
    if (_class != null && !_hasClass(card, _class!)) return false;
    if (_rarity != null && _rarityOf(card) != _rarity) return false;
    final query = _query.trim().toLowerCase();
    return query.isEmpty || card.name.toLowerCase().contains(query);
  }

  @override
  Widget build(BuildContext context) {
    final catalogState = ref.watch(catalogProvider);
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Card catalog')),
      body: AppBackground(
        embers: true,
        child: catalogState.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Text(
              'Could not load the cards: $error',
              style: const TextStyle(color: AppColors.error),
            ),
          ),
          data: _buildCatalog,
        ),
      ),
    );
  }

  Widget _buildCatalog(CardCatalog catalog) {
    final classes = {
      for (final card in catalog.cards)
        ...switch (card) {
          Creature(:final cardClass) => [cardClass],
          Item(:final classes) => classes,
          _ => const <CardClass>[],
        },
    }.toList()..sort((a, b) => a.name.compareTo(b.name));
    final cards = catalog.cards.where(_passesFilters).toList();

    final compact = context.isCompactHeight;
    final filters = <Widget>[
      SizedBox(
        width: 220,
        child: TextField(
          onChanged: (value) => setState(() => _query = value),
          decoration: const InputDecoration(
            hintText: 'Search by name',
            prefixIcon: Icon(Icons.search),
          ),
        ),
      ),
      ChoiceChip(
        label: const Text('All'),
        selected: _type == null,
        onSelected: (_) => setState(() => _type = null),
      ),
      for (final type in _CardType.values)
        ChoiceChip(
          label: Text(type.label),
          selected: _type == type,
          onSelected: (_) => setState(() => _type = type),
        ),
      FilterDropdown<CardClass?>(
        value: _class,
        hint: 'Class',
        items: [
          const DropdownMenuItem(child: Text('Any Class')),
          for (final cardClass in classes)
            DropdownMenuItem(value: cardClass, child: Text(cardClass.name)),
        ],
        onChanged: (value) => setState(() => _class = value),
      ),
      RarityChip(
        label: 'All rarities',
        color: AppColors.lavender,
        selected: _rarity == null,
        onTap: () => setState(() => _rarity = null),
      ),
      for (final rarity in Rarity.values)
        RarityChip(
          label: _capitalized(rarity.name),
          color: rarityAccent(rarity),
          selected: _rarity == rarity,
          onTap: () =>
              setState(() => _rarity = _rarity == rarity ? null : rarity),
        ),
      Text(
        '${cards.length} of ${catalog.cards.length} cards',
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: AppColors.lavender),
      ),
    ];

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.all(compact ? AppSpacing.sm : AppSpacing.lg),
          // En pantallas bajas los filtros ocupan una sola fila que se
          // desplaza, para dejar espacio a las cartas.
          child: compact
              ? FadingHorizontalScroll(
                  child: Row(
                    children: [
                      for (final filter in filters)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: filter,
                        ),
                    ],
                  ),
                )
              : Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: filters,
                ),
        ),
        Expanded(
          child: cards.isEmpty
              ? const EmptyState(
                  title: 'No cards match these filters.',
                  hint: 'Try another search or clear a filter.',
                )
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.sm,
                    AppSpacing.lg,
                    AppSpacing.lg,
                  ),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 170,
                    childAspectRatio: cardAspectRatio,
                    crossAxisSpacing: AppSpacing.md,
                    mainAxisSpacing: AppSpacing.md,
                  ),
                  itemCount: cards.length,
                  itemBuilder: (context, index) {
                    final card = cards[index];
                    return LayoutBuilder(
                      builder: (context, constraints) {
                        void open() =>
                            showCardDetail(context, card, catalog, shiny: true);
                        final rarity = _rarityOf(card);
                        return TiltCardButton(
                          glow: accentOfCard(card),
                          radius: constraints.maxHeight * 0.04,
                          onActivate: open,
                          idleGlow: idleGlowOf(rarity),
                          shiny:
                              rarity == Rarity.epic ||
                              rarity == Rarity.legendary,
                          child: CardView(
                            card: card,
                            catalog: catalog,
                            height: constraints.maxHeight,
                            onTap: open,
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}
