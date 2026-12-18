import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../../core/layout/screen_size.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/widgets/fading_scroll_row.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/app_panel.dart';
import '../../../core/widgets/coins_chip.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/filter_dropdown.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/theme/rarity_colors.dart';
import '../../../core/widgets/game_widgets.dart';
import '../../catalog/catalog_providers.dart';
import '../../catalog/domain/card_catalog.dart';
import '../../collection/collection_providers.dart';
import '../../collection/domain/collection.dart';
import '../../match/presentation/widgets/card_view.dart';
import '../../profile/profile_providers.dart';
import '../deck_providers.dart';
import '../domain/collection_limit.dart';
import '../domain/saved_deck.dart';
import 'deck_builder_controller.dart';
import 'deck_panel_widgets.dart';
import 'flying_card.dart';
import 'saved_decks_dialog.dart';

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

/// Pantalla para armar y guardar un mazo (RF-03).
///
/// A la izquierda, las cartas de la colección con búsqueda y filtros; a la
/// derecha, el panel del mazo con su contador, el Initial Effect y la lista
/// de cartas elegidas.
class DeckBuilderScreen extends ConsumerStatefulWidget {
  /// Crea la pantalla.
  const DeckBuilderScreen({super.key});

  @override
  ConsumerState<DeckBuilderScreen> createState() => _DeckBuilderScreenState();
}

class _DeckBuilderScreenState extends ConsumerState<DeckBuilderScreen> {
  _CardType? _type;
  CardClass? _class;
  Rarity? _rarity;
  String _query = '';
  final _nameController = TextEditingController();

  /// Marca el panel del mazo, para saber adónde vuela la carta que se agrega.
  final _deckPanelKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _nameController.text = ref.read(deckBuilderProvider).name;
    Future.microtask(_loadInitialDeckIfEmpty);
  }

  Future<void> _loadInitialDeckIfEmpty() async {
    final current = ref.read(deckBuilderProvider);
    if (current.copies.isNotEmpty || current.initialEffectId != null) return;
    final repository = ref.read(deckRepositoryProvider);
    final decks = await repository.loadAll();
    if (!mounted || decks.isEmpty) return;
    final activeId = await repository.loadActiveId();
    final target = activeId == null
        ? decks.last
        : decks.firstWhere((d) => d.id == activeId, orElse: () => decks.last);
    if (!mounted) return;
    final afterAwait = ref.read(deckBuilderProvider);
    if (afterAwait.copies.isNotEmpty || afterAwait.initialEffectId != null) {
      return;
    }
    ref.read(deckBuilderProvider.notifier).load(target);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  bool _passesFilters(GameCard card) {
    if (card is InitialEffect && !isSelectableInitialEffect(card)) {
      return false;
    }
    if (_type != null && !_type!.matches(card)) return false;
    if (_class != null && !_hasClass(card, _class!)) return false;
    if (_rarity != null && _rarityOf(card) != _rarity) return false;
    final query = _query.trim().toLowerCase();
    return query.isEmpty || card.name.toLowerCase().contains(query);
  }

  /// Muestra [message] abajo, sin tapar el panel del mazo.
  void _showMessage(String message) {
    final compact = context.isCompactHeight;
    final panelWidth = compact ? 300.0 : 360.0;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          margin: EdgeInsets.only(
            left: AppSpacing.lg,
            right: panelWidth + 2 * AppSpacing.lg,
            bottom: AppSpacing.lg,
          ),
        ),
      );
  }

  /// Agrega [card] al mazo si está en la [collection], o explica por qué no
  /// se puede (RF-03, CU-05). Si se agrega y se conoce de dónde salió
  /// ([from]), la carta vuela hacia el panel del mazo.
  void _add(
    GameCard card,
    Collection collection,
    CardCatalog catalog, {
    Rect? from,
  }) {
    final limit = explainCollectionLimit(
      card,
      ref.read(deckBuilderProvider),
      collection,
    );
    if (limit != null) {
      _showMessage(limit);
      return;
    }
    final reason = ref.read(deckBuilderProvider.notifier).add(card);
    if (reason != null) {
      _showMessage(reason);
    } else if (from != null) {
      _fly(card, catalog, from);
    }
  }

  /// Lanza la copia de [card] desde [from] hasta el panel del mazo.
  void _fly(GameCard card, CardCatalog catalog, Rect from) {
    if (AppMotion.reduced(context)) return;
    final box = _deckPanelKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached) return;
    final panel = box.localToGlobal(Offset.zero) & box.size;
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => FlyingCard(
        card: card,
        catalog: catalog,
        from: from,
        to: Offset(panel.center.dx, panel.top + 72),
        onDone: entry.remove,
      ),
    );
    Overlay.of(context).insert(entry);
  }

  Future<void> _save(SavedDeck deck) async {
    final named = deck.name.trim().isEmpty
        ? deck.copyWith(name: 'My deck')
        : deck;
    final repository = ref.read(deckRepositoryProvider);
    try {
      await repository.save(named);
      final previousActiveId = await repository.loadActiveId();
      final becameActive = previousActiveId != named.id;
      await repository.saveActiveId(named.id);
      ref.invalidate(savedDecksProvider);
      ref.invalidate(activeDeckIdProvider);
      if (!mounted) return;
      ref.read(deckBuilderProvider.notifier).load(named);
      _showMessage(
        becameActive
            ? 'Saved "${named.name}" and set as your active deck'
            : 'Saved "${named.name}"',
      );
    } on Object catch (error) {
      if (mounted) _showMessage('Could not save the deck: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(deckBuilderProvider, (_, deck) {
      if (_nameController.text != deck.name) _nameController.text = deck.name;
    });
    final catalogState = ref.watch(catalogProvider);
    final collectionState = ref.watch(collectionProvider);
    final coins = ref.watch(profileProvider).value?.coins;
    final compact = context.isCompactHeight;
    final loaded = catalogState.value;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Deck Builder'),
        toolbarHeight: compact ? 44 : null,
        // En pantallas bajas los botones del mazo van arriba, donde no
        // quitan espacio al panel.
        actions: loaded == null
            ? null
            : [
                ..._topButtons(loaded, compact: compact),
                if (!compact) ...[
                  const SizedBox(width: AppSpacing.sm),
                  CoinsChip(coins: coins),
                ],
                const SizedBox(width: AppSpacing.md),
              ],
      ),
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
          data: (catalog) => collectionState.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(
              child: Text(
                'Could not load your collection: $error',
                style: const TextStyle(color: AppColors.error),
              ),
            ),
            data: (collection) => Row(
              children: [
                Expanded(
                  child: _buildCatalogPanel(catalog, collection, compact),
                ),
                _buildDeckPanel(catalog, collection, compact),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Botones de arriba: Mis mazos y Nuevo; en pantallas bajas, también Save.
  List<Widget> _topButtons(CardCatalog catalog, {required bool compact}) {
    final notifier = ref.read(deckBuilderProvider.notifier);
    void openDecks() => showSavedDecksDialog(context, catalog);
    if (!compact) {
      return [
        TextButton.icon(
          icon: const Icon(Icons.folder_open),
          label: const Text('My decks'),
          onPressed: openDecks,
        ),
        TextButton.icon(
          icon: const Icon(Icons.note_add_outlined),
          label: const Text('New deck'),
          onPressed: notifier.clear,
        ),
      ];
    }
    final deck = ref.watch(deckBuilderProvider);
    final valid = deck.issuesIn(catalog).isEmpty;
    return [
      IconButton(
        tooltip: 'My decks',
        icon: const Icon(Icons.folder_open),
        onPressed: openDecks,
      ),
      IconButton(
        tooltip: 'New deck',
        icon: const Icon(Icons.note_add_outlined),
        onPressed: notifier.clear,
      ),
      FilledButton.icon(
        icon: const Icon(Icons.save),
        label: const Text('Save'),
        onPressed: valid ? () => _save(deck) : null,
      ),
    ];
  }

  Widget _buildCatalogPanel(
    CardCatalog catalog,
    Collection collection,
    bool compact,
  ) {
    final deck = ref.watch(deckBuilderProvider);
    // Las cartas que el profesor desactivó no se pueden agregar al mazo.
    final inactive = catalog.inactiveIds;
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
      FilterDropdown<_CardType?>(
        value: _type,
        hint: 'Type',
        items: [
          const DropdownMenuItem(child: Text('All types')),
          for (final type in _CardType.values)
            DropdownMenuItem(value: type, child: Text(type.label)),
        ],
        onChanged: (value) => setState(() => _type = value),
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
      FilterDropdown<Rarity?>(
        value: _rarity,
        hint: 'Rarity',
        items: [
          const DropdownMenuItem(child: Text('All rarities')),
          for (final rarity in Rarity.values)
            DropdownMenuItem(
              value: rarity,
              child: Text(_capitalized(rarity.name)),
            ),
        ],
        onChanged: (value) => setState(() => _rarity = value),
      ),
      Text(
        '${cards.length} cards',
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
          child: FadingHorizontalScroll(
            child: Row(
              children: [
                for (final filter in filters)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                    child: filter,
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: cards.isEmpty
              ? const EmptyState(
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
                    maxCrossAxisExtent: 150,
                    childAspectRatio: cardAspectRatio,
                    crossAxisSpacing: AppSpacing.md,
                    mainAxisSpacing: AppSpacing.md,
                  ),
                  itemCount: cards.length,
                  itemBuilder: (context, index) {
                    final card = cards[index];
                    final isInitial = card is InitialEffect;
                    final count = isInitial
                        ? (deck.initialEffectId == card.id ? 1 : 0)
                        : deck.copiesOf(card.id);
                    final limit = isInitial
                        ? 1
                        : collection
                              .copiesOf(card.id)
                              .clamp(0, DeckRules.maxCopies);
                    final isDisabled = inactive.contains(card.id);
                    final gridCard = _GridCard(
                      card: card,
                      catalog: catalog,
                      count: count,
                      limit: limit,
                      onAdd: (from) =>
                          _add(card, collection, catalog, from: from),
                    );
                    if (!isDisabled) return gridCard;
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        Opacity(opacity: 0.45, child: gridCard),
                        Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.red.shade700,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              "DISABLED",
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildDeckPanel(
    CardCatalog catalog,
    Collection collection,
    bool compact,
  ) {
    final deck = ref.watch(deckBuilderProvider);
    final notifier = ref.read(deckBuilderProvider.notifier);
    final issues = deck.issuesIn(catalog);
    final initialEffect = deck.initialEffectIn(catalog);
    final entries =
        [
          for (final entry in deck.copies.entries)
            if (catalog.byId(entry.key) case final found?)
              (card: found.card, copies: entry.value),
        ]..sort((a, b) {
          final byType = _typeIndex(a.card).compareTo(_typeIndex(b.card));
          return byType != 0 ? byType : a.card.name.compareTo(b.card.name);
        });

    int copiesOf(_CardType type) => entries
        .where((e) => type.matches(e.card))
        .fold(0, (sum, e) => sum + e.copies);

    // La lista va agrupada por tipo, con un encabezado por grupo.
    final rows = <Widget>[];
    _CardType? current;
    for (final entry in entries) {
      final type = _CardType.values[_typeIndex(entry.card)];
      if (type != current) {
        current = type;
        rows.add(DeckSectionHeader(label: type.label, copies: copiesOf(type)));
      }
      rows.add(
        DeckRow(
          card: entry.card,
          copies: entry.copies,
          catalog: catalog,
          onAdd: () => _add(entry.card, collection, catalog),
          onRemove: () => notifier.remove(entry.card),
        ),
      );
    }

    // El encabezado del panel (nombre, avance, curva e Initial Effect) se
    // desplaza junto con la lista de cartas, así nunca deja a la lista sin
    // espacio ni se sale del panel en pantallas bajas. En pantallas altas el
    // botón Save queda fijo abajo.
    Widget layout(
      List<Widget> header,
      List<Widget> body,
      VoidCallback? onSave,
    ) {
      if (compact) {
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [...header, ...body],
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: ListView(children: [...header, ...body])),
          const SizedBox(height: AppSpacing.md),
          GradientButton(onPressed: onSave, child: const Text('Save deck')),
        ],
      );
    }

    final theme = Theme.of(context);
    final slotHeight = compact ? 56.0 : 88.0;
    final empty = Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
      child: Text(
        'Tap a card to add it.',
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.lavender),
      ),
    );
    final margin = compact ? AppSpacing.sm : AppSpacing.md;

    return SizedBox(
      key: _deckPanelKey,
      width: (compact ? 300.0 : 360.0) + margin,
      child: Padding(
        padding: EdgeInsets.fromLTRB(0, margin, margin, margin),
        child: AppPanel(
          padding: EdgeInsets.all(compact ? AppSpacing.md : AppSpacing.lg),
          child: layout(
            [
              TextField(
                controller: _nameController,
                onChanged: notifier.rename,
                decoration: const InputDecoration(
                  labelText: 'Deck name',
                  isDense: true,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              DeckProgress(count: deck.cardCount),
              if (!compact) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'From ${DeckRules.minCards} to ${DeckRules.maxCards} cards, '
                  'up to ${DeckRules.maxCopies} copies of each, plus 1 Initial '
                  'Effect.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.lavender,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              DeckTypeSummary(
                creatures: copiesOf(_CardType.creature),
                items: copiesOf(_CardType.item),
                effects: copiesOf(_CardType.effect),
              ),
              DeckHints(hints: [for (final issue in issues) deckHint(issue)]),
              ...[
                const SizedBox(height: AppSpacing.md),
                DeckCurve(
                  powers:
                      {
                        for (final e in entries)
                          if (e.card is Creature) (e.card as Creature).power: 0,
                      }..updateAll(
                        (power, _) => entries
                            .where(
                              (e) =>
                                  e.card is Creature &&
                                  (e.card as Creature).power == power,
                            )
                            .fold(0, (sum, e) => sum + e.copies),
                      ),
                  rarities: {
                    for (final rarity in Rarity.values)
                      rarity: entries
                          .where((e) => _rarityOf(e.card) == rarity)
                          .fold(0, (sum, e) => sum + e.copies),
                  },
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  InitialEffectSlot(
                    height: slotHeight,
                    catalog: catalog,
                    effect: initialEffect,
                    onPick: () =>
                        setState(() => _type = _CardType.initialEffect),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: initialEffect == null
                        ? Text(
                            'Initial Effect: tap the slot to pick one.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppColors.lavender,
                            ),
                          )
                        : Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Initial Effect',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(color: AppColors.lavender),
                                    ),
                                    Text(
                                      initialEffect.name,
                                      style: theme.textTheme.titleSmall,
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Remove Initial Effect',
                                icon: const Icon(Icons.close),
                                onPressed: () => notifier.remove(initialEffect),
                              ),
                            ],
                          ),
                  ),
                ],
              ),
              const Divider(height: AppSpacing.xl),
            ],
            entries.isEmpty ? [empty] : rows,
            issues.isEmpty ? () => _save(deck) : null,
          ),
        ),
      ),
    );
  }

  int _typeIndex(GameCard card) =>
      _CardType.values.indexWhere((type) => type.matches(card));
}

/// Carta del catálogo en la grilla: un toque la agrega al mazo.
///
/// Arriba lleva cuántas copias van en el mazo sobre las que se pueden poner
/// ("1/3"); al llegar al máximo se ve apagada. Sube al pasar el mouse o al
/// enfocarla con el teclado.
class _GridCard extends StatelessWidget {
  const _GridCard({
    required this.card,
    required this.catalog,
    required this.count,
    required this.limit,
    required this.onAdd,
  });

  final GameCard card;
  final CardCatalog catalog;
  final int count;

  /// Copias que se pueden poner: las del mazo hasta 3 o las de la colección.
  final int limit;

  /// Se tocó la carta; recibe dónde está en pantalla, para animar su viaje.
  final ValueChanged<Rect?> onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isInitial = card is InitialEffect;
    final maxed = !isInitial && count >= limit;

    return LayoutBuilder(
      builder: (context, constraints) {
        void tap() {
          final box = context.findRenderObject();
          onAdd(
            box is RenderBox && box.attached
                ? box.localToGlobal(Offset.zero) & box.size
                : null,
          );
        }

        return Semantics(
          container: true,
          label: isInitial
              ? '${card.name}, ${count > 0 ? 'selected' : 'Initial Effect'}'
              : '${card.name}, $count of $limit in the deck',
          child: TiltCardButton(
            glow: accentOfCard(card),
            radius: constraints.maxHeight * 0.04,
            onActivate: tap,
            idleGlow: idleGlowOf(_rarityOf(card)),
            shiny: switch (_rarityOf(card)) {
              Rarity.epic || Rarity.legendary => true,
              _ => false,
            },
            child: Stack(
              // El contador asoma por la esquina para no tapar el tipo de la
              // carta.
              clipBehavior: Clip.none,
              children: [
                CardView(
                  card: card,
                  catalog: catalog,
                  height: constraints.maxHeight,
                  highlighted: count > 0,
                  dimmed: maxed,
                  onTap: tap,
                ),
                if (count > 0)
                  Positioned(
                    top: -AppSpacing.sm,
                    right: -AppSpacing.sm,
                    child: AnimatedSwitcher(
                      duration: AppMotion.of(context, AppMotion.quick),
                      transitionBuilder: (child, animation) =>
                          ScaleTransition(scale: animation, child: child),
                      child: Container(
                        key: ValueKey('$count/$limit'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: maxed
                                ? const [AppColors.success, AppColors.success]
                                : const [
                                    AppColors.primaryStart,
                                    AppColors.primaryEnd,
                                  ],
                          ),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          border: Border.all(
                            color: AppColors.backgroundBottom,
                            width: 2,
                          ),
                        ),
                        child: Text(
                          isInitial ? '✓' : '$count/$limit',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.onPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
