import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/widgets/app_panel.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../catalog/catalog_providers.dart';
import '../../../catalog/domain/card_catalog.dart';
import '../../../collection/data/local_collection_repository.dart';
import '../../../collection/domain/collection.dart';
import '../../../history/data/local_card_acquisition_repository.dart';
import '../../../history/domain/card_acquisition_record.dart';
import '../../../match/presentation/widgets/card_view.dart';
import '../domain/student_account.dart';
import '../roster_providers.dart';

final _studentCollectionProvider = FutureProvider.autoDispose
    .family<Collection, String>((ref, username) async {
      final catalog = await ref.watch(catalogProvider.future);
      return LocalCollectionRepository(
        username: username,
        catalog: catalog,
      ).load();
    });

final _studentAcquisitionsProvider = FutureProvider.autoDispose
    .family<List<CardAcquisitionRecord>, String>(
      (ref, username) =>
          LocalCardAcquisitionRepository(username: username).loadAll(),
    );

/// Vista de perfil de un estudiante: resumen, colección visual y actividad.
class StudentProfileScreen extends ConsumerWidget {
  const StudentProfileScreen({super.key, required this.student});

  final StudentAccount student;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(studentOverviewProvider(student.username));
    final collection = ref.watch(_studentCollectionProvider(student.username));
    final history = ref.watch(_studentAcquisitionsProvider(student.username));
    final catalog = ref.watch(catalogProvider).value;

    final records = history.value ?? const <CardAcquisitionRecord>[];
    final coinsSpent = records.fold<int>(0, (s, r) => s + r.coinsSpent);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(student.username),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.collections_bookmark_outlined), text: 'Collection'),
              Tab(icon: Icon(Icons.history), text: 'Activity'),
            ],
          ),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: overview.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => const Text('Could not load student stats.'),
                data: (o) => AppPanel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.md,
                  ),
                  child: Wrap(
                    spacing: AppSpacing.xl,
                    runSpacing: AppSpacing.sm,
                    alignment: WrapAlignment.spaceAround,
                    children: [
                      _StatChip(Icons.monetization_on_outlined, 'Coins', '${o.coins}'),
                      _StatChip(Icons.shopping_bag_outlined, 'Spent', '$coinsSpent'),
                      _StatChip(Icons.style_outlined, 'Cards', '${o.totalCards}'),
                      _StatChip(
                        Icons.collections_bookmark_outlined,
                        'Different',
                        '${o.distinctCards}',
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _CollectionTab(collection: collection, catalog: catalog),
                  _ActivityTab(history: history, catalog: catalog),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip(this.icon, this.label, this.value);

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20, color: AppColors.lavender),
        const SizedBox(width: AppSpacing.xs),
        Text('$label: ', style: theme.textTheme.bodyMedium),
        Text(
          value,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}

class _CollectionTab extends StatelessWidget {
  const _CollectionTab({required this.collection, required this.catalog});

  final AsyncValue<Collection> collection;
  final CardCatalog? catalog;

  @override
  Widget build(BuildContext context) {
    return collection.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const Center(child: Text('Could not load collection.')),
      data: (col) {
        final entries = col.copies.entries
            .map((e) => (
                  cardId: e.key,
                  quantity: e.value.values.fold<int>(0, (s, v) => s + v),
                ))
            .where((e) => e.quantity > 0)
            .toList()
          ..sort((a, b) => a.cardId.compareTo(b.cardId));
        if (entries.isEmpty) {
          return const EmptyState(
            icon: Icons.style_outlined,
            title: 'No cards yet',
            hint: 'Cards this student owns will appear here.',
          );
        }
        return GridView.builder(
          padding: const EdgeInsets.all(AppSpacing.lg),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 150,
            childAspectRatio: 1000 / 1415,
            crossAxisSpacing: AppSpacing.md,
            mainAxisSpacing: AppSpacing.md,
          ),
          itemCount: entries.length,
          itemBuilder: (_, index) {
            final item = entries[index];
            final entry = catalog?.byId(item.cardId);
            if (entry == null || catalog == null) {
              return AppPanel(
                child: Center(
                  child: Text(
                    '${item.cardId}\nx${item.quantity}',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }
            return Stack(
              fit: StackFit.expand,
              children: [
                CardView(
                  card: entry.card,
                  catalog: catalog!,
                  height: 180,
                ),
                if (item.quantity > 1)
                  Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.78),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.orange),
                      ),
                      child: Text(
                        'x${item.quantity}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

class _ActivityTab extends StatelessWidget {
  const _ActivityTab({required this.history, required this.catalog});

  final AsyncValue<List<CardAcquisitionRecord>> history;
  final CardCatalog? catalog;

  String _dateText(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    return history.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const Center(child: Text('Could not load activity.')),
      data: (records) {
        if (records.isEmpty) {
          return const EmptyState(
            icon: Icons.history,
            title: 'No activity yet',
            hint: 'Redeemed codes and purchased packs will appear here.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(AppSpacing.lg),
          itemCount: records.length,
          separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
          itemBuilder: (_, index) {
            final record = records[index];
            final isCode = record.source == AcquisitionSource.code;
            final accent = isCode ? AppColors.orange : AppColors.lavender;
            final title = isCode
                ? 'Code: ${record.code ?? "Reward"}'
                : 'Card Pack';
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
              borderColor: accent.withValues(alpha: 0.5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isCode ? Icons.redeem : Icons.style,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: Theme.of(context).textTheme.titleSmall),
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
                                  if (catalog!.byId(id) case final entry?)
                                    CardView(
                                      card: entry.card,
                                      catalog: catalog!,
                                      height: 104,
                                    )
                                  else
                                    Chip(label: Text(id)),
                              ],
                            )
                          else
                            Text(record.cardIds.join(', ')),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
