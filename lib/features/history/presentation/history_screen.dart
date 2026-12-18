import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/app_panel.dart';
import '../../../core/widgets/empty_state.dart';
import '../domain/match_record.dart';
import '../../catalog/catalog_providers.dart';
import '../../match/presentation/widgets/card_view.dart';

import '../domain/card_acquisition_record.dart';

import '../history_providers.dart';

/// Historial del estudiante: sus partidas y las cartas que ha obtenido
/// (CU-13).
class HistoryScreen extends StatelessWidget {
  /// Crea la pantalla.
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('History'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Matches'),
              Tab(text: 'Cards obtained'),
            ],
          ),
        ),
        body: const AppBackground(
          child: TabBarView(children: [_MatchesTab(), _CardsObtainedTab()]),
        ),
      ),
    );
  }
}

class _MatchesTab extends ConsumerWidget {
  const _MatchesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(matchHistoryProvider);
    return history.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const _Message('Could not load your matches.'),
      data: (records) => records.isEmpty
          ? const EmptyState(
              icon: Icons.emoji_events_outlined,
              title: 'No matches yet',
              hint: 'Play a Clash and your results will show up here.',
            )
          : ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.lg),
              itemCount: records.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
              itemBuilder: (_, index) => _MatchTile(record: records[index]),
            ),
    );
  }
}

class _MatchTile extends StatelessWidget {
  const _MatchTile({required this.record});

  final MatchRecord record;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (label, color, icon) = switch (record.outcome) {
      MatchOutcome.win => ('Victory', AppColors.success, Icons.emoji_events),
      MatchOutcome.loss => ('Defeat', AppColors.error, Icons.close),
      MatchOutcome.draw => ('Draw', AppColors.lavender, Icons.drag_handle),
    };
    return AppPanel(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      borderColor: color.withValues(alpha: 0.5),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.18),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$label · ${record.myTrophies} – ${record.opponentTrophies} trophies',
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '${_modeText(record)} · ${_dateText(record.playedAt)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.lavender,
                  ),
                ),
              ],
            ),
          ),
          if (!record.synced) ...[
            const SizedBox(width: AppSpacing.md),
            const Icon(
              Icons.cloud_off_outlined,
              size: 18,
              color: AppColors.lavender,
            ),
            const SizedBox(width: AppSpacing.xs),
            Text(
              'Not synced yet',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.lavender,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

String _modeText(MatchRecord record) => switch (record.mode) {
  MatchMode.vsSystem => switch (record.difficulty) {
    MatchDifficulty.easy => 'vs System (Easy)',
    MatchDifficulty.normal => 'vs System (Normal)',
    null => 'vs System',
  },
  MatchMode.localOneVsOne => '1 vs 1',
};

String _dateText(DateTime date) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.year}-${two(date.month)}-${two(date.day)} '
      '${two(date.hour)}:${two(date.minute)}';
}

class _CardsObtainedTab extends ConsumerWidget {
  const _CardsObtainedTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(cardAcquisitionHistoryProvider);
    final catalog = ref.watch(catalogProvider).value;
    return history.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const _Message('Could not load your obtained cards.'),
      data: (records) => records.isEmpty
          ? const EmptyState(
              icon: Icons.style_outlined,
              title: 'No cards obtained yet',
              hint: 'Cards from packs and codes will be listed here.',
            )
          : ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.lg),
              itemCount: records.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
              itemBuilder: (_, index) {
                final record = records[index];
                final isCode = record.source == AcquisitionSource.code;
                final title = isCode
                    ? 'Code: ${record.code ?? "Reward"}'
                    : 'Card Pack';
                final cardNames = record.cardIds.map((id) {
                  final card = catalog?.byId(id);
                  return card?.card.name ?? id;
                }).toList();
                final meta = <String>[
                  _dateText(record.obtainedAt),
                  if (record.coinsSpent > 0) '-${record.coinsSpent} coins',
                  if (record.coinsGained > 0) '+${record.coinsGained} coins',
                ].join(' · ');
                return AppPanel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.md,
                  ),
                  borderColor: (isCode ? AppColors.orange : AppColors.lavender)
                      .withValues(alpha: 0.5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: (isCode ? AppColors.orange : AppColors.lavender)
                              .withValues(alpha: 0.18),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          isCode ? Icons.redeem : Icons.style,
                          color: isCode ? AppColors.orange : AppColors.lavender,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              meta,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: AppColors.lavender),
                            ),
                            if (record.cardIds.isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.sm),
                              if (catalog != null)
                                Wrap(
                                  spacing: AppSpacing.sm,
                                  runSpacing: AppSpacing.sm,
                                  children: [
                                    for (final id in record.cardIds)
                                      if (catalog.byId(id) case final entry?)
                                        CardView(
                                          card: entry.card,
                                          catalog: catalog,
                                          height: 112,
                                        )
                                      else
                                        Chip(label: Text(id)),
                                  ],
                                )
                              else
                                Text(
                                  cardNames.join(', '),
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyLarge,
      ),
    ),
  );
}
