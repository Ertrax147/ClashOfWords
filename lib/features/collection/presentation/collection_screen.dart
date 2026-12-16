import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/rarity_colors.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/filter_dropdown.dart';
import '../../../core/widgets/hover_lift.dart';
import '../../catalog/catalog_providers.dart';
import '../../catalog/domain/card_catalog.dart';
import '../../match/presentation/widgets/card_detail.dart';
import '../../match/presentation/widgets/card_view.dart';
import '../collection_providers.dart';
import '../domain/collection.dart';

enum _Show { all, owned, missing }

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

/// Álbum de cartas del estudiante (CU-10): todas las cartas del catálogo en
/// su lugar, las que tiene a color y con su número de copias, y las que le
/// faltan como siluetas grises con un "?".
///
/// Arriba va el avance ("22 of 422 cards"). Se puede buscar por nombre y
/// filtrar por tipo, Class, Rarity y por tenidas o faltantes; tocar una carta
/// que se tiene la abre agrandada.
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
  _Show _show = _Show.all;
  String _query = '';

  bool _passesFilters(GameCard card, int copies) {
    if (_type != null && !_type!.matches(card)) return false;
    if (_class != null && !_hasClass(card, _class!)) return false;
    if (_rarity != null && _rarityOf(card) != _rarity) return false;
    if (_show == _Show.owned && copies == 0) return false;
    if (_show == _Show.missing && copies > 0) return false;
    final query = _query.trim().toLowerCase();
    // Una carta que no se tiene no revela su nombre: solo se busca entre las
    // tenidas.
    if (query.isEmpty) return true;
    return copies > 0 && card.name.toLowerCase().contains(query);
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
            data: (collection) => _buildAlbum(catalog, collection),
          ),
        ),
      ),
    );
  }

  Widget _buildAlbum(CardCatalog catalog, Collection collection) {
    final all = catalog.cards;
    final ownedCount = all.where((c) => collection.copiesOf(c.id) > 0).length;
    final classes = {
      for (final card in all)
        ...switch (card) {
          Creature(:final cardClass) => [cardClass],
          Item(:final classes) => classes,
          _ => const <CardClass>[],
        },
    }.toList()..sort((a, b) => a.name.compareTo(b.name));
    // Se conserva el número de cada carta en el álbum aunque se filtre.
    final slots = <(int, GameCard)>[
      for (var i = 0; i < all.length; i++)
        if (_passesFilters(all[i], collection.copiesOf(all[i].id)))
          (i + 1, all[i]),
    ];

    final compact = MediaQuery.sizeOf(context).height < 600;
    final filters = <Widget>[
      SizedBox(
        width: 220,
        child: TextField(
          onChanged: (value) => setState(() => _query = value),
          decoration: const InputDecoration(
            hintText: 'Search your cards',
            prefixIcon: Icon(Icons.search),
          ),
        ),
      ),
      for (final show in _Show.values)
        ChoiceChip(
          label: Text(switch (show) {
            _Show.all => 'All',
            _Show.owned => 'Owned',
            _Show.missing => 'Missing',
          }),
          selected: _show == show,
          onSelected: (_) => setState(() => _show = show),
        ),
      for (final type in _CardType.values)
        ChoiceChip(
          label: Text(type.label),
          selected: _type == type,
          onSelected: (_) =>
              setState(() => _type = _type == type ? null : type),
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
    ];

    final rarityChips = <Widget>[
      _RarityChip(
        label: 'All rarities',
        color: AppColors.lavender,
        selected: _rarity == null,
        onTap: () => setState(() => _rarity = null),
      ),
      for (final rarity in Rarity.values)
        _RarityChip(
          label: _capitalized(rarity.name),
          color: rarityAccent(rarity),
          progress:
              '${all.where((c) => _rarityOf(c) == rarity && collection.copiesOf(c.id) > 0).length}'
              '/${all.where((c) => _rarityOf(c) == rarity).length}',
          selected: _rarity == rarity,
          onTap: () =>
              setState(() => _rarity = _rarity == rarity ? null : rarity),
        ),
    ];

    Widget row(List<Widget> items) => compact
        ? SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final item in items)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                    child: item,
                  ),
              ],
            ),
          )
        : Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: items,
          );

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? AppSpacing.sm : AppSpacing.lg,
            compact ? AppSpacing.xs : AppSpacing.md,
            compact ? AppSpacing.sm : AppSpacing.lg,
            0,
          ),
          child: _AlbumProgress(owned: ownedCount, total: all.length),
        ),
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? AppSpacing.sm : AppSpacing.lg,
            vertical: compact ? AppSpacing.xs : AppSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              row(filters),
              const SizedBox(height: AppSpacing.sm),
              row(rarityChips),
            ],
          ),
        ),
        Expanded(
          child: slots.isEmpty
              ? const EmptyState(
                  icon: Icons.style_outlined,
                  title: 'No cards match these filters.',
                  hint: 'Try another search or clear a filter.',
                )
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
                  itemCount: slots.length,
                  itemBuilder: (context, index) {
                    final (number, card) = slots[index];
                    final copies = collection.copiesOf(card.id);
                    return LayoutBuilder(
                      builder: (context, constraints) => copies == 0
                          ? _MissingSlot(
                              number: number,
                              rarity: _rarityOf(card),
                              height: constraints.maxHeight,
                            )
                          : _CollectionCard(
                              card: card,
                              catalog: catalog,
                              height: constraints.maxHeight,
                              count: copies,
                              onTap: () =>
                                  showCardDetail(context, card, catalog),
                            ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

/// Barra de avance del álbum: "22 of 422 cards" y el porcentaje.
class _AlbumProgress extends StatelessWidget {
  const _AlbumProgress({required this.owned, required this.total});

  final int owned;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fraction = total == 0 ? 0.0 : owned / total;
    return Semantics(
      container: true,
      label: '$owned of $total cards collected',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: AppColors.panel,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: AppColors.panelBorder),
          ),
          child: Row(
            children: [
              const Icon(Icons.auto_stories, color: AppColors.orange),
              const SizedBox(width: AppSpacing.md),
              Text(
                '$owned of $total cards',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: SizedBox(
                    height: 12,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        const ColoredBox(color: AppColors.input),
                        TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: fraction),
                          duration: AppMotion.of(
                            context,
                            const Duration(milliseconds: 700),
                          ),
                          curve: Curves.easeOutCubic,
                          builder: (context, value, _) => FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: value,
                            heightFactor: 1,
                            child: const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    AppColors.primaryStart,
                                    AppColors.primaryEnd,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Text(
                '${(fraction * 100).floor()}%',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: AppColors.lavender,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Filtro de Rarity: un punto de color, el nombre y cuántas tiene.
class _RarityChip extends StatelessWidget {
  const _RarityChip({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
    this.progress,
  });

  final String label;
  final Color color;
  final String? progress;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: progress == null ? label : '$label $progress',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.quick),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs + 2,
          ),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.22) : AppColors.input,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: selected ? color : color.withValues(alpha: 0.35),
              width: selected ? 2 : 1,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.4),
                      blurRadius: 10,
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(label, style: theme.textTheme.labelLarge),
              if (progress != null) ...[
                const SizedBox(width: AppSpacing.sm),
                Text(
                  progress!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.lavender,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Lugar de una carta que el estudiante todavía no tiene: una silueta gris
/// con un "?", el número que ocupa en el álbum y el color de su Rarity.
class _MissingSlot extends StatelessWidget {
  const _MissingSlot({
    required this.number,
    required this.rarity,
    required this.height,
  });

  final int number;
  final Rarity? rarity;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(height * 0.04);
    final tint = rarity == null ? AppColors.lavender : rarityAccent(rarity!);
    return Semantics(
      container: true,
      label: 'Card $number, not collected yet',
      child: ExcludeSemantics(
        child: Container(
          height: height,
          width: height * cardAspectRatio,
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF2B2838), Color(0xFF1B1926)],
            ),
            border: Border.all(color: const Color(0xFF3B374D), width: 2),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Text(
                '?',
                style: theme.textTheme.displayMedium?.copyWith(
                  color: const Color(0xFF4B4660),
                  fontWeight: FontWeight.w700,
                  fontSize: height * 0.34,
                ),
              ),
              Positioned(
                left: AppSpacing.sm,
                top: AppSpacing.sm,
                child: Text(
                  '#$number',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFF6B6682),
                  ),
                ),
              ),
              Positioned(
                bottom: AppSpacing.sm,
                child: Container(
                  width: 28,
                  height: 4,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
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
        glowColor: accentOfCard(card),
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
