import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/match_record.dart';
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
        appBar: AppBar(
          title: const Text('History'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Matches'),
              Tab(text: 'Cards obtained'),
            ],
          ),
        ),
        body: const TabBarView(children: [_MatchesTab(), _CardsObtainedTab()]),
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
          ? const _Message('No matches yet')
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: records.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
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
    final (label, color, icon) = switch (record.outcome) {
      MatchOutcome.win => (
        'Victory',
        Colors.green.shade800,
        Icons.emoji_events,
      ),
      MatchOutcome.loss => ('Defeat', Colors.red.shade800, Icons.close),
      MatchOutcome.draw => (
        'Draw',
        Colors.blueGrey.shade700,
        Icons.drag_handle,
      ),
    };
    return Card(
      child: ListTile(
        minVerticalPadding: 12,
        leading: CircleAvatar(
          backgroundColor: color,
          foregroundColor: Colors.white,
          child: Icon(icon),
        ),
        title: Text(
          '$label · ${record.myTrophies} – ${record.opponentTrophies} trophies',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${_modeText(record)} · ${_dateText(record.playedAt)}',
          style: const TextStyle(fontSize: 14),
        ),
        trailing: record.synced
            ? null
            : const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.cloud_off_outlined, size: 18),
                  SizedBox(width: 4),
                  Text('Not synced yet', style: TextStyle(fontSize: 14)),
                ],
              ),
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

/// Cartas obtenidas: se llena cuando exista la colección (etapa 4), que
/// guarda el origen y la fecha de cada carta (API-21).
class _CardsObtainedTab extends StatelessWidget {
  const _CardsObtainedTab();

  @override
  Widget build(BuildContext context) => const _Message('No cards obtained yet');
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
        style: const TextStyle(fontSize: 18),
      ),
    ),
  );
}
