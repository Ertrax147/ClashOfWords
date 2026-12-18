import '../../../history/domain/match_history_repository.dart';
import '../../../history/domain/match_record.dart';
import '../../courses/domain/roster_repository.dart';
import '../domain/stats_repository.dart';

/// Calcula las estadísticas con el historial que hay en esta tablet.
class LocalStatsRepository implements StatsRepository {
  /// Crea el repositorio. [historyFor] entrega el historial del estudiante
  /// pedido.
  const LocalStatsRepository({required this.roster, required this.historyFor});

  /// Cursos y estudiantes.
  final RosterRepository roster;

  /// Historial de un estudiante, por nombre de usuario.
  final MatchHistoryRepository Function(String username) historyFor;

  @override
  Future<CourseStats> forCourse(String courseId) async {
    final students = await roster.students(courseId);
    final stats = <PlayerStats>[];
    for (final student in students) {
      final records = await historyFor(student.username).loadMine();
      stats.add(PlayerStats.fromRecords(student.username, records));
    }
    stats.sort((a, b) => a.username.compareTo(b.username));
    return CourseStats(stats);
  }

  @override
  Future<List<MatchRecord>> recentMatches(
    String username, {
    int limit = 10,
  }) async {
    final records = await historyFor(username).loadMine();
    return records.take(limit).toList();
  }
}
