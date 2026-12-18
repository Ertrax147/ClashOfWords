import '../../../history/domain/match_record.dart';

/// Resumen de partidas de un estudiante (CU-14).
class PlayerStats {
  /// Crea el resumen a partir de las [records] del estudiante.
  factory PlayerStats.fromRecords(String username, List<MatchRecord> records) {
    var wins = 0;
    var losses = 0;
    var draws = 0;
    var vsSystem = 0;
    DateTime? last;
    for (final record in records) {
      switch (record.outcome) {
        case MatchOutcome.win:
          wins++;
        case MatchOutcome.loss:
          losses++;
        case MatchOutcome.draw:
          draws++;
      }
      if (record.mode == MatchMode.vsSystem) vsSystem++;
      if (last == null || record.playedAt.isAfter(last)) {
        last = record.playedAt;
      }
    }
    return PlayerStats._(
      username: username,
      wins: wins,
      losses: losses,
      draws: draws,
      vsSystem: vsSystem,
      lastPlayedAt: last,
    );
  }

  /// Crea el resumen con los totales ya calculados, por ejemplo los que
  /// entrega el servidor (API-27, API-28).
  const PlayerStats.fromTotals({
    required String username,
    required int wins,
    required int losses,
    required int draws,
    required int vsSystem,
    DateTime? lastPlayedAt,
  }) : this._(
         username: username,
         wins: wins,
         losses: losses,
         draws: draws,
         vsSystem: vsSystem,
         lastPlayedAt: lastPlayedAt,
       );

  const PlayerStats._({
    required this.username,
    required this.wins,
    required this.losses,
    required this.draws,
    required this.vsSystem,
    required this.lastPlayedAt,
  });

  /// Nombre de usuario del estudiante.
  final String username;

  /// Partidas ganadas.
  final int wins;

  /// Partidas perdidas.
  final int losses;

  /// Partidas empatadas.
  final int draws;

  /// Partidas jugadas contra el sistema.
  final int vsSystem;

  /// Cuándo jugó por última vez, o `null` si nunca jugó.
  final DateTime? lastPlayedAt;

  /// Partidas jugadas en total.
  int get played => wins + losses + draws;

  /// Partidas jugadas en 1 vs 1.
  int get oneVsOne => played - vsSystem;

  /// Porcentaje de victorias entre 0 y 100, o `null` si no jugó.
  int? get winRatePercent => played == 0 ? null : (wins * 100 / played).round();
}

/// Estadísticas de un curso: un resumen por estudiante (CU-14).
class CourseStats {
  /// Crea las estadísticas del curso con sus [students].
  const CourseStats(this.students);

  /// Un resumen por estudiante del curso.
  final List<PlayerStats> students;

  /// Partidas jugadas por todo el curso.
  int get played => students.fold(0, (sum, s) => sum + s.played);

  /// Victorias de todo el curso.
  int get wins => students.fold(0, (sum, s) => sum + s.wins);

  /// Estudiantes que jugaron al menos una partida.
  int get activeStudents => students.where((s) => s.played > 0).length;

  /// Porcentaje de victorias del curso, o `null` si nadie jugó.
  int? get winRatePercent => played == 0 ? null : (wins * 100 / played).round();
}

/// De dónde salen las estadísticas del panel del profesor.
///
/// Hoy se calculan con el historial guardado en esta tablet. Con Supabase
/// vendrán del servidor y cubrirán también las partidas de otras tablets.
abstract interface class StatsRepository {
  /// Estadísticas de los estudiantes del curso [courseId].
  Future<CourseStats> forCourse(String courseId);

  /// Las partidas más recientes de [username], de la más nueva a la más
  /// antigua.
  Future<List<MatchRecord>> recentMatches(String username, {int limit = 10});
}
