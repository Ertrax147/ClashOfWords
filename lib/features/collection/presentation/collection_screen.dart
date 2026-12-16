import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/hover_lift.dart';
import '../../catalog/catalog_providers.dart';
import '../../catalog/domain/card_catalog.dart';
import '../../match/presentation/widgets/card_detail.dart';
import '../../match/presentation/widgets/card_view.dart';
import '../collection_providers.dart';
import '../domain/collection.dart';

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

/// Las cartas que tiene el estudiante, con cuántas copias de cada una
/// (CU-10). Se puede buscar por nombre y filtrar por tipo, Class y Rarity;
/// tocar una carta abre su vista ampliada.
class CollectionScreen extends ConsumerStatefulWidget {
  /// Crea la pantalla.
  const CollectionScreen({super.key});

  @override
  ConsumerState<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends ConsumerState<CollectionScreen> {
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
    final collectionState = ref.watch(collectionProvider);
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Collection')),
      body: AppBackground(
        child: catalogState.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Text(
              'Could not load the cards: $error',
              style: const TextStyle(color: AppColors.error),
            ),
          ),
          data: (catalog) => collectionState.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(
              child: Text(
                'Could not load your collection: $error',
                style: const TextStyle(color: AppColors.error),
              ),
            ),
            data: (collection) => _buildCollection(catalog, collection),
          ),
        ),
      ),
    );
  }

  Widget _buildCollection(CardCatalog catalog, Collection collection) {
    final owned = catalog.cards.where(
      (card) => collection.copiesOf(card.id) > 0,
    );
    final classes = {
      for (final card in owned)
        ...switch (card) {
          Creature(:final cardClass) => [cardClass],
          Item(:final classes) => classes,
          _ => const <CardClass>[],
        },
    }.toList()..sort((a, b) => a.name.compareTo(b.name));
    final cards = owned.where(_passesFilters).toList();

    final compact = MediaQuery.sizeOf(context).height < 600;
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
      _FilterDropdown<CardClass?>(
        value: _class,
        hint: 'Class',
        items: [
          const DropdownMenuItem(child: Text('Any Class')),
          for (final cardClass in classes)
            DropdownMenuItem(value: cardClass, child: Text(cardClass.name)),
        ],
        onChanged: (value) => setState(() => _class = value),
      ),
      _FilterDropdown<Rarity?>(
        value: _rarity,
        hint: 'Rarity',
        items: [
          const DropdownMenuItem(child: Text('Any Rarity')),
          for (final rarity in Rarity.values)
            DropdownMenuItem(
              value: rarity,
              child: Text(_capitalized(rarity.name)),
            ),
        ],
        onChanged: (value) => setState(() => _rarity = value),
      ),
      Text(
        '${cards.length} of ${owned.length} cards',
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
              ? SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final filter in filters)
                        Padding(
                          padding: const EdgeInsets.only(right: AppSpacing.sm),
                          child: filter,
                        ),
                    ],
                  ),
                )
              : Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: filters,
                ),
        ),
        Expanded(
          child: cards.isEmpty
              ? const _EmptyState()
              : GridView.builder(
                  padding: const EdgeInsets.only(
                    top: AppSpacing.sm,
                    left: AppSpacing.lg,
                    right: AppSpacing.lg,
                    bottom: AppSpacing.lg,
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
                      builder: (context, constraints) => _CollectionCard(
                        card: card,
                        catalog: catalog,
                        height: constraints.maxHeight,
                        count: collection.copiesOf(card.id),
                        onTap: () => showCardDetail(context, card, catalog),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

/// Carta de la colección con un contador de copias (CU-10).
class _CollectionCard extends StatelessWidget {
  const _CollectionCard({
    required this.card,
    required this.catalog,
    required this.height,
    required this.count,
    required this.onTap,
  });

  final GameCard card;
  final CardCatalog catalog;
  final double height;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      label: '${card.name}, $count ${count == 1 ? 'copy' : 'copies'}',
      child: HoverLift(
        radius: height * 0.04,
        onActivate: onTap,
        child: Stack(
          // El contador asoma por la esquina para no tapar el tipo de la
          // carta.
          clipBehavior: Clip.none,
          children: [
            CardView(
              card: card,
              catalog: catalog,
              height: height,
              onTap: onTap,
            ),
            Positioned(
              top: -AppSpacing.sm,
              right: -AppSpacing.sm,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.primaryStart, AppColors.primaryEnd],
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(
                    color: AppColors.backgroundBottom,
                    width: 2,
                  ),
                ),
                child: Text(
                  '×$count',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.onPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lista desplegable de un filtro, con el mismo fondo, borde y radio que los
/// campos de texto.
class _FilterDropdown<T> extends StatelessWidget {
  const _FilterDropdown({
    required this.value,
    required this.hint,
    required this.items,
    required this.onChanged,
  });

  final T value;
  final String hint;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: minTouchTarget),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.input,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: AppColors.panelBorder),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          hint: Text(hint),
          style: Theme.of(context).textTheme.bodyLarge,
          items: items,
          onChanged: onChanged,
          dropdownColor: AppColors.panel,
          borderRadius: BorderRadius.circular(AppRadius.control),
          focusColor: Colors.transparent,
        ),
      ),
    );
  }
}

/// Nada coincide con los filtros: lo dice y deja ver qué hacer.
class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.search_off, size: 48, color: AppColors.lavender),
          const SizedBox(height: AppSpacing.md),
          Text('No cards match these filters.', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Try another search or clear a filter.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.lavender,
            ),
          ),
        ],
      ),
    );
  }
}
