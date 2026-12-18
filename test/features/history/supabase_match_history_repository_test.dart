import 'package:clash_of_words/features/history/data/local_match_history_repository.dart';
import 'package:clash_of_words/features/history/data/supabase_match_history_repository.dart';
import 'package:clash_of_words/features/history/domain/match_record.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  MatchRecord recordWith(String id, DateTime playedAt) => MatchRecord(
    id: id,
    mode: MatchMode.vsSystem,
    difficulty: MatchDifficulty.easy,
    outcome: MatchOutcome.win,
    myTrophies: 6,
    opponentTrophies: 4,
    playedAt: playedAt,
  );

  test('sends the match to registrar-partidas and marks it synced', () async {
    final sent = <Map<String, dynamic>>[];
    final repository = SupabaseMatchHistoryRepository(
      local: const LocalMatchHistoryRepository(username: 'ana'),
      invokeFunction: (fn, body) async {
        expect(fn, 'registrar-partidas');
        final partidas = (body['partidas'] as List).cast<Map<String, dynamic>>();
        sent.addAll(partidas);
        return {
          'aceptadas': [for (final p in partidas) p['id']],
          'duplicadas': <String>[],
          'rechazadas': <Object>[],
        };
      },
      loadRemote: () async => const [],
    );

    await repository.record(recordWith('m1', DateTime.utc(2026, 12, 18, 10)));

    expect(sent, hasLength(1));
    expect(sent.single['modalidad'], 'contra_sistema');
    expect(sent.single['dificultad'], 'facil');
    expect(sent.single['resultado'], 'victoria');
    expect(sent.single['trofeos'], 6);
    final local = await const LocalMatchHistoryRepository(
      username: 'ana',
    ).loadMine();
    expect(local.single.synced, isTrue);
  });

  test('keeps the match pending when the server fails', () async {
    final repository = SupabaseMatchHistoryRepository(
      local: const LocalMatchHistoryRepository(username: 'ana'),
      invokeFunction: (_, _) async => throw Exception('offline'),
      loadRemote: () async => throw Exception('offline'),
    );

    await repository.record(recordWith('m1', DateTime(2026, 12, 18, 10)));
    final mine = await repository.loadMine();

    expect(mine.single.id, 'm1');
    expect(mine.single.synced, isFalse);
  });

  test('merges cloud matches with local ones, newest first', () async {
    final repository = SupabaseMatchHistoryRepository(
      local: const LocalMatchHistoryRepository(username: 'ana'),
      invokeFunction: (_, body) async => {
        'aceptadas': [
          for (final p in (body['partidas'] as List)) (p as Map)['id'],
        ],
      },
      loadRemote: () async => [
        {
          'id': 'other-tablet',
          'modalidad': 'local_1v1',
          'dificultad': null,
          'resultado': 'derrota',
          'trofeos': 2,
          'jugada_en': '2026-12-17T10:00:00Z',
        },
        {
          'id': 'm1',
          'modalidad': 'contra_sistema',
          'dificultad': 'facil',
          'resultado': 'victoria',
          'trofeos': 6,
          'jugada_en': '2026-12-18T10:00:00Z',
        },
      ],
    );

    await repository.record(recordWith('m1', DateTime.utc(2026, 12, 18, 10)));
    final mine = await repository.loadMine();

    expect(mine.map((r) => r.id), ['m1', 'other-tablet']);
    // La local conserva los trofeos del rival, que la nube no guarda.
    expect(mine.first.opponentTrophies, 4);
    expect(mine.last.mode, MatchMode.localOneVsOne);
    expect(mine.last.outcome, MatchOutcome.loss);
  });
}
