import 'package:clash_of_words/features/history/domain/match_record.dart';
import 'package:clash_of_words/features/teacher/stats/data/supabase_stats_repository.dart';
import 'package:clash_of_words/features/teacher/stats/domain/stats_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeLocalStats implements StatsRepository {
  @override
  Future<CourseStats> forCourse(String courseId) async => const CourseStats([]);

  @override
  Future<List<MatchRecord>> recentMatches(
    String username, {
    int limit = 10,
  }) async => const [];
}

void main() {
  test('maps the course stats from estadisticas-curso', () async {
    final repository = SupabaseStatsRepository(
      localFallback: _FakeLocalStats(),
      invokeFunction: (fn, body) async {
        expect(fn, 'estadisticas-curso');
        expect(body['curso_id'], 'course-1');
        return {
          'por_estudiante': [
            {
              'nombre_usuario': 'ana',
              'victorias': 2,
              'derrotas': 1,
              'empates': 1,
              'contra_sistema': 3,
              'ultima_partida': '2026-12-18T10:00:00Z',
            },
            {
              'nombre_usuario': 'bruno',
              'victorias': 0,
              'derrotas': 0,
              'empates': 0,
              'contra_sistema': 0,
              'ultima_partida': null,
            },
          ],
        };
      },
    );

    final stats = await repository.forCourse('course-1');

    expect(stats.played, 4);
    expect(stats.activeStudents, 1);
    expect(stats.students.first.username, 'ana');
    expect(stats.students.first.oneVsOne, 1);
    expect(stats.students.first.winRatePercent, 50);
    expect(stats.students.last.lastPlayedAt, isNull);
  });

  test('maps the recent matches from estadisticas-estudiante', () async {
    final repository = SupabaseStatsRepository(
      localFallback: _FakeLocalStats(),
      invokeFunction: (fn, body) async {
        expect(fn, 'estadisticas-estudiante');
        expect(body['nombre_usuario'], 'ana');
        return {
          'partidas_recientes': [
            {
              'id': 'm1',
              'modalidad': 'contra_sistema',
              'dificultad': 'normal',
              'resultado': 'empate',
              'trofeos': 3,
              'jugada_en': '2026-12-18T10:00:00Z',
            },
          ],
        };
      },
    );

    final matches = await repository.recentMatches('ana');

    expect(matches.single.outcome, MatchOutcome.draw);
    expect(matches.single.difficulty, MatchDifficulty.normal);
    expect(matches.single.myTrophies, 3);
  });

  test('falls back to the local stats when the server fails', () async {
    final repository = SupabaseStatsRepository(
      localFallback: _FakeLocalStats(),
      invokeFunction: (_, _) async => throw Exception('offline'),
    );

    expect((await repository.forCourse('course-1')).students, isEmpty);
    expect(await repository.recentMatches('ana'), isEmpty);
  });
}
