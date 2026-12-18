import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/widgets/card_inspector.dart';
import '../../../../core/widgets/filter_dropdown.dart';
import '../../../catalog/catalog_providers.dart';
import '../../../catalog/domain/card_catalog.dart';
import '../../../../core/widgets/game_ui.dart';
import '../../../../core/widgets/game_widgets.dart';
import 'card_editor_dialogs.dart';

/// Tipo de carta para filtrar la lista.
enum _TypeFilter {
  all('All types'),
  creature('Creatures'),
  item('Items'),
  effect('Effects'),
  initialEffect('Initial Effects');

  const _TypeFilter(this.label);

  final String label;

  bool matches(GameCard card) => switch (this) {
    all => true,
    creature => card is Creature,
    item => card is Item,
    effect => card is Effect,
    initialEffect => card is InitialEffect,
  };
}

/// Estado de la carta para filtrar la lista.
enum _StatusFilter {
  all('All cards'),
  active('Active'),
  disabled('Disabled');

  const _StatusFilter(this.label);

  final String label;

  bool matches(CatalogEntry entry) => switch (this) {
    all => true,
    active => entry.active,
    disabled => !entry.active,
  };
}

/// Cartas del catálogo en el panel del profesor: se pueden ver y desactivar o
/// reactivar (CU-02, RF-02).
///
/// Una carta desactivada no sale en los sobres y un mazo que la tenga deja de
/// ser válido.
class CardsAdminScreen extends ConsumerStatefulWidget {
  /// Crea la pantalla.
  const CardsAdminScreen({super.key});

  @override
  ConsumerState<CardsAdminScreen> createState() => _CardsAdminScreenState();
}

class _CardsAdminScreenState extends ConsumerState<CardsAdminScreen> {
  String _query = '';
  _TypeFilter _type = _TypeFilter.all;
  _StatusFilter _status = _StatusFilter.all;
  bool _table = false;

  Future<void> _toggle(CatalogEntry entry, bool active) async {
    await ref
        .read(catalogAdminRepositoryProvider)
        .setActive(entry.card.id, active: active);
    ref.invalidate(catalogProvider);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            active
                ? '${entry.card.name} is active again.'
                : '${entry.card.name} was disabled.',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final catalog = ref.watch(catalogProvider);
    return catalog.when(
      loading: () => const Center(
        child: CircularProgressIndicator(semanticsLabel: 'Loading cards'),
      ),
      error: (_, _) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Could not load the cards.', style: theme.textTheme.bodyLarge),
            TextButton(
              onPressed: () => ref.invalidate(catalogProvider),
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
      data: (catalog) {
        final query = _query.trim().toLowerCase();
        final shown = [
          for (final entry in catalog.entries)
            if (_type.matches(entry.card) &&
                _status.matches(entry) &&
                (query.isEmpty ||
                    entry.card.name.toLowerCase().contains(query)))
              entry,
        ];
        final disabled = catalog.inactiveIds.length;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Entrance(
                offset: const Offset(0, -0.2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionHeader(
                      icon: Icons.style,
                      title: 'Cards',
                      subtitle:
                          '${catalog.entries.length} cards · $disabled disabled',
                      actions: [
                        PanelButton(
                          icon: Icons.add,
                          label: 'New card',
                          onPressed: () async {
                            if (await showNewCardDialog(context) &&
                                context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Card created.')),
                              );
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      spacing: AppSpacing.md,
                      runSpacing: AppSpacing.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 260,
                          child: TextField(
                            key: const ValueKey('cards-search-field'),
                            onChanged: (value) =>
                                setState(() => _query = value),
                            decoration: const InputDecoration(
                              hintText: 'Search by name',
                              prefixIcon: Icon(Icons.search),
                            ),
                          ),
                        ),
                        FilterDropdown<_TypeFilter>(
                          value: _type,
                          hint: 'Type',
                          items: [
                            for (final type in _TypeFilter.values)
                              DropdownMenuItem(
                                value: type,
                                child: Text(type.label),
                              ),
                          ],
                          onChanged: (value) =>
                              setState(() => _type = value ?? _TypeFilter.all),
                        ),
                        FilterDropdown<_StatusFilter>(
                          value: _status,
                          hint: 'Status',
                          items: [
                            for (final status in _StatusFilter.values)
                              DropdownMenuItem(
                                value: status,
                                child: Text(status.label),
                              ),
                          ],
                          onChanged: (value) => setState(
                            () => _status = value ?? _StatusFilter.all,
                          ),
                        ),
                        SegmentedButton<bool>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(
                              value: false,
                              icon: Icon(Icons.grid_view),
                              tooltip: 'Grid view',
                            ),
                            ButtonSegment(
                              value: true,
                              icon: Icon(Icons.table_rows),
                              tooltip: 'Table view',
                            ),
                          ],
                          selected: {_table},
                          onSelectionChanged: (value) =>
                              setState(() => _table = value.first),
                        ),
                        Text(
                          '${shown.length} shown',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.lavender,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: shown.isEmpty
                  ? const EmptyIllustration(
                      icon: Icons.search_off,
                      title: 'No cards match',
                      hint: 'Try another name or filter.',
                    )
                  : _table
                  ? ListView.builder(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.sm,
                        AppSpacing.lg,
                        AppSpacing.xl,
                      ),
                      itemCount: shown.length,
                      itemBuilder: (_, index) => _CardRow(
                        entry: shown[index],
                        onEdit: () async {
                          if (await showCardEditorDialog(
                                context,
                                shown[index],
                              ) &&
                              context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Card saved.')),
                            );
                          }
                        },
                        onChanged: (active) => _toggle(shown[index], active),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.sm,
                        AppSpacing.lg,
                        AppSpacing.xl,
                      ),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 196,
                            childAspectRatio: 0.56,
                            crossAxisSpacing: AppSpacing.lg,
                            mainAxisSpacing: AppSpacing.lg,
                          ),
                      itemCount: shown.length,
                      itemBuilder: (_, index) => Entrance(
                        index: index,
                        offset: const Offset(0, 0.2),
                        child: _CardTile(
                          entry: shown[index],
                          onEdit: () async {
                            if (await showCardEditorDialog(
                                  context,
                                  shown[index],
                                ) &&
                                context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Card saved.')),
                              );
                            }
                          },
                          onChanged: (active) => _toggle(shown[index], active),
                        ),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// Una carta del catálogo: el arte grande con un marco del color de su Rarity
/// que brilla y se inclina al pasar el mouse, el nombre abajo y, sobre el
/// arte, el interruptor de activa/desactivada y el botón de editar.
class _CardTile extends StatelessWidget {
  const _CardTile({
    required this.entry,
    required this.onChanged,
    required this.onEdit,
  });

  final CatalogEntry entry;
  final VoidCallback onEdit;
  final ValueChanged<bool> onChanged;

  static Rarity? _rarityOf(GameCard card) => switch (card) {
    Creature(:final rarity) => rarity,
    Item(:final rarity) => rarity,
    Effect(:final rarity) => rarity,
    InitialEffect() => null,
  };

  static const _grey = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0, 0, 0, 0.55, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final card = entry.card;
    final active = entry.active;
    final rarity = _rarityOf(card);
    final accent = rarity == null ? Colors.amberAccent : rarityColor(rarity);
    final frameWidth = switch (rarity) {
      Rarity.epic || Rarity.legendary => 3.5,
      Rarity.rare => 3.0,
      _ => 2.5,
    };
    final art = Image.asset(
      entry.imageAsset,
      fit: BoxFit.cover,
      cacheWidth: 400,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => const ColoredBox(
        color: AppColors.input,
        child: Center(child: Icon(Icons.style_outlined, size: 48)),
      ),
    );
    // Brillo por Rarity: las comunes quedan planas, las raras brillan en el
    // borde y las épicas y legendarias tienen reflejo holográfico.
    final shine = switch (rarity) {
      Rarity.common => 0.0,
      Rarity.uncommon => 0.14,
      Rarity.rare => 0.5,
      Rarity.epic || Rarity.legendary => 0.6,
      null => 0.5,
    };
    return TiltCard(
      glow: active ? accent : AppColors.panelBorder,
      enabled: active,
      glare: rarity != Rarity.common,
      holo: active && (rarity == Rarity.epic || rarity == Rarity.legendary),
      idleGlow: active ? shine : 0,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: const Color(0xFF16122A),
          border: Border.all(
            color: active ? accent : AppColors.panelBorder,
            width: frameWidth,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    active
                        ? art
                        : ColorFiltered(colorFilter: _grey, child: art),
                    Positioned.fill(
                      child: Semantics(
                        button: true,
                        label: 'Inspect ${card.name}',
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => showCardViewer(
                              context,
                              asset: entry.imageAsset,
                              accent: accent,
                              speakText: card.name,
                              shiny:
                                  rarity == Rarity.epic ||
                                  rarity == Rarity.legendary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Placa con el nombre y los datos, bajo el arte.
              Container(
                height: 92,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      accent.withValues(alpha: active ? 0.32 : 0.08),
                      const Color(0xFF16122A),
                    ],
                  ),
                  border: Border(
                    top: BorderSide(color: accent.withValues(alpha: 0.6)),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      card.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        _ArtButton(
                          child: IconButton(
                            tooltip: 'Edit ${card.name}',
                            onPressed: onEdit,
                            visualDensity: VisualDensity.compact,
                            iconSize: 20,
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                            icon: const Icon(Icons.edit_outlined),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: _ArtButton(
                              child: Padding(
                                padding: const EdgeInsets.only(left: 8),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          active ? 'Active' : 'Disabled',
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                color: active
                                                    ? AppColors.success
                                                    : AppColors.lavender,
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                      ),
                                    ),
                                    Semantics(
                                      label:
                                          '${active ? 'Disable' : 'Enable'} ${card.name}',
                                      child: SizedBox(
                                        width: 46,
                                        height: 32,
                                        child: FittedBox(
                                          child: Switch(
                                            key: ValueKey(
                                              'card-switch-${card.id}',
                                            ),
                                            value: active,
                                            onChanged: onChanged,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fila de la vista de tabla: miniatura, nombre, tipo, Rarity, interruptor de
/// activa/desactivada y botón de editar.
class _CardRow extends StatelessWidget {
  const _CardRow({
    required this.entry,
    required this.onChanged,
    required this.onEdit,
  });

  final CatalogEntry entry;
  final VoidCallback onEdit;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final card = entry.card;
    final active = entry.active;
    final rarity = _CardTile._rarityOf(card);
    final accent = rarity == null ? Colors.amberAccent : rarityColor(rarity);
    final type = switch (card) {
      Creature() => 'Creature',
      Item() => 'Item',
      Effect() => 'Effect',
      InitialEffect() => 'Initial Effect',
    };
    final rarityLabel = rarity == null
        ? '—'
        : rarity.name[0].toUpperCase() + rarity.name.substring(1);
    final muted = active ? null : AppColors.lavender;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.input,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border(
            left: BorderSide(
              color: active ? accent : AppColors.panelBorder,
              width: 4,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: Image.asset(
                    entry.imageAsset,
                    fit: BoxFit.cover,
                    alignment: const Alignment(0, -0.5),
                    cacheWidth: 120,
                    excludeFromSemantics: true,
                    errorBuilder: (_, _, _) =>
                        const Icon(Icons.style_outlined, size: 20),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                flex: 3,
                child: Text(
                  card.name,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(color: muted),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  type,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.lavender,
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  rarityLabel,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: active ? accent : AppColors.lavender,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                active ? 'Active' : 'Disabled',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: active ? AppColors.success : AppColors.lavender,
                ),
              ),
              Semantics(
                label: '${active ? 'Disable' : 'Enable'} ${card.name}',
                child: Switch(
                  key: ValueKey('card-switch-${card.id}'),
                  value: active,
                  onChanged: onChanged,
                ),
              ),
              IconButton(
                tooltip: 'Edit ${card.name}',
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cápsula oscura y translúcida para los controles sobre el arte.
class _ArtButton extends StatelessWidget {
  const _ArtButton({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xFF0E0A1F).withValues(alpha: 0.78),
      borderRadius: BorderRadius.circular(AppRadius.pill),
      border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
    ),
    child: child,
  );
}
