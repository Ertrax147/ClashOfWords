import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/widgets/app_panel.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/filter_dropdown.dart';
import '../../../catalog/catalog_providers.dart';
import '../../../catalog/domain/card_catalog.dart';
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
              child: Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(
                    header: true,
                    child: Text('Cards', style: theme.textTheme.titleMedium),
                  ),
                  FilledButton.icon(
                    onPressed: () async {
                      if (await showNewCardDialog(context) && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Card created.')),
                        );
                      }
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('New card'),
                  ),
                  Text(
                    '${catalog.entries.length} cards · $disabled disabled',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.lavender,
                    ),
                  ),
                  SizedBox(
                    width: 220,
                    child: TextField(
                      key: const ValueKey('cards-search-field'),
                      onChanged: (value) => setState(() => _query = value),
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
                        DropdownMenuItem(value: type, child: Text(type.label)),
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
                    onChanged: (value) =>
                        setState(() => _status = value ?? _StatusFilter.all),
                  ),
                ],
              ),
            ),
            Expanded(
              child: shown.isEmpty
                  ? const EmptyState(
                      title: 'No cards match',
                      hint: 'Try another name or filter.',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        0,
                        AppSpacing.lg,
                        AppSpacing.lg,
                      ),
                      itemCount: shown.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.sm),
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
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// Una carta de la lista, con su estado y el interruptor para cambiarlo.
class _CardRow extends StatelessWidget {
  const _CardRow({
    required this.entry,
    required this.onChanged,
    required this.onEdit,
  });

  final CatalogEntry entry;
  final VoidCallback onEdit;
  final ValueChanged<bool> onChanged;

  static String _detailOf(GameCard card) => switch (card) {
    Creature(:final rarity, :final cardClass) =>
      'Creature · ${rarity.name} · ${cardClass.name}',
    Item(:final rarity, :final classes) =>
      'Item · ${rarity.name}'
          '${classes.isEmpty ? '' : ' · ${classes.map((c) => c.name).join(', ')}'}',
    Effect(:final rarity) => 'Effect · ${rarity.name}',
    InitialEffect() => 'Initial Effect',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final card = entry.card;
    final active = entry.active;
    return Opacity(
      opacity: active ? 1 : 0.6,
      child: AppPanel(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.asset(
                entry.imageAsset,
                width: 36,
                height: 50,
                fit: BoxFit.cover,
                cacheWidth: 72,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const SizedBox(
                  width: 36,
                  height: 50,
                  child: Icon(Icons.style_outlined),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    card.name,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(
                    _detailOf(card),
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.lavender,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Edit ${card.name}',
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined),
            ),
            Text(
              active ? 'Active' : 'Disabled',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: active ? AppColors.success : AppColors.lavender,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Semantics(
              label: '${active ? 'Disable' : 'Enable'} ${card.name}',
              child: Switch(
                key: ValueKey('card-switch-${card.id}'),
                value: active,
                onChanged: onChanged,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
