import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../catalog/domain/card_catalog.dart';
import '../../shop/presentation/shop_dialog_frame.dart';
import '../deck_providers.dart';
import 'deck_builder_controller.dart';

/// Abre la lista de mazos guardados.
Future<void> showSavedDecksDialog(BuildContext context, CardCatalog catalog) =>
    showAppDialog<void>(
      context: context,
      builder: (_) => _SavedDecksDialog(catalog: catalog),
    );

/// Lista de mazos guardados, para seguir armando uno, usarlo para jugar o
/// borrarlo.
class _SavedDecksDialog extends ConsumerWidget {
  const _SavedDecksDialog({required this.catalog});

  final CardCatalog catalog;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final decks = ref.watch(savedDecksProvider);
    final activeId = ref.watch(activeDeckIdProvider).value;
    return ShopDialogFrame(
      icon: Icons.folder_open,
      iconColor: AppColors.lavender,
      title: 'My decks',
      maxWidth: 520,
      child: decks.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Text('Could not load the decks: $error'),
        data: (decks) => decks.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Text(
                  'You have not saved any deck yet.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.lavender,
                  ),
                ),
              )
            : Column(
                children: [
                  for (final deck in decks)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Material(
                        color: AppColors.input,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            AppRadius.control,
                          ),
                          side: BorderSide(
                            color: deck.id == activeId
                                ? AppColors.orange
                                : AppColors.panelBorder,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          title: Text(
                            deck.name.isEmpty ? 'Untitled' : deck.name,
                            style: theme.textTheme.titleSmall,
                          ),
                          subtitle: Text(
                            '${deck.cardCount} cards · '
                            '${deck.initialEffectIn(catalog)?.name ?? 'No Initial Effect'}'
                            '${deck.id == activeId ? ' · Active' : ''}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.lavender,
                            ),
                          ),
                          onTap: () {
                            ref.read(deckBuilderProvider.notifier).load(deck);
                            Navigator.of(context).pop();
                          },
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: deck.id == activeId
                                    ? 'Active deck'
                                    : 'Use this deck to play',
                                icon: Icon(
                                  deck.id == activeId
                                      ? Icons.star
                                      : Icons.star_border,
                                  color: deck.id == activeId
                                      ? AppColors.orange
                                      : null,
                                ),
                                onPressed: deck.issuesIn(catalog).isNotEmpty
                                    ? null
                                    : () async {
                                        await ref
                                            .read(deckRepositoryProvider)
                                            .saveActiveId(deck.id);
                                        ref.invalidate(activeDeckIdProvider);
                                      },
                              ),
                              IconButton(
                                tooltip: 'Delete',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () async {
                                  await ref
                                      .read(deckRepositoryProvider)
                                      .delete(deck.id);
                                  ref.invalidate(savedDecksProvider);
                                  ref.invalidate(activeDeckIdProvider);
                                },
                              ),
                            ],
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
