import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/supabase/api_error.dart';
import '../../../history/domain/match_record.dart';
import '../domain/stats_repository.dart';

/// Invoca una Edge Function de estadísticas. Permite desacoplar la red en
/// pruebas unitarias.
typedef StatsFunctionInvoker =
    Future<Map<String, dynamic>> Function(
      String functionName,
      Map<String, dynamic> body,
    );

/// Estadísticas del panel del profesor calculadas en el servidor (CU-08):
/// `estadisticas-curso` (API-27) y `estadisticas-estudiante` (API-28).
///
/// Cubren las partidas de todas las tablets. Si el servidor no responde, se
/// usa [localFallback], que solo ve el historial de esta tablet.
class SupabaseStatsRepository implements StatsRepository {
  /// Crea el repositorio.
  SupabaseStatsRepository({
    required StatsRepository localFallback,
    StatsFunctionInvoker? invokeFunction,
    SupabaseClient? client,
  }) : _localFallback = localFallback,
       _invokeFunction = invokeFunction,
       _client = client;

  final StatsRepository _localFallback;
  final StatsFunctionInvoker? _invokeFunction;
  final SupabaseClient? _client;

  SupabaseClient get _supabase => _client ?? Supabase.instance.client;

  @override
  Future<CourseStats> forCourse(String courseId) async {
    try {
      final data = await _call('estadisticas-curso', {'curso_id': courseId});
      final rows = data['por_estudiante'];
      if (rows is! List) return _localFallback.forCourse(courseId);
      return CourseStats([
        for (final row in rows)
          if (row is Map) _playerFrom(Map<String, dynamic>.from(row)),
      ]);
    } on Object {
      return _localFallback.forCourse(courseId);
    }
  }

  @override
  Future<List<MatchRecord>> recentMatches(
    String username, {
    int limit = 10,
  }) async {
    try {
      final data = await _call('estadisticas-estudiante', {
        'nombre_usuario': username,
      });
      final rows = data['partidas_recientes'];
      if (rows is! List) return _localFallback.recentMatches(username, limit: limit);
      return rows
          .whereType<Map>()
          .map((row) => _matchFrom(Map<String, dynamic>.from(row)))
          .whereType<MatchRecord>()
          .take(limit)
          .toList();
    } on Object {
      return _localFallback.recentMatches(username, limit: limit);
    }
  }

  Future<Map<String, dynamic>> _call(
    String functionName,
    Map<String, dynamic> body,
  ) async {
    final custom = _invokeFunction;
    if (custom != null) return custom(functionName, body);
    try {
      final response = await _supabase.functions.invoke(
        functionName,
        body: body,
      );
      final data = response.data;
      if (data is Map<String, dynamic>) return data;
      if (data is Map) return Map<String, dynamic>.from(data);
      return const {};
    } on FunctionException catch (e) {
      throw ApiError.fromBody(e.details, statusCode: e.status);
    }
  }

  static int _int(Object? raw) => (raw as num?)?.toInt() ?? 0;

  static PlayerStats _playerFrom(Map<String, dynamic> row) =>
      PlayerStats.fromTotals(
        username: '${row['nombre_usuario'] ?? ''}',
        wins: _int(row['victorias']),
        losses: _int(row['derrotas']),
        draws: _int(row['empates']),
        vsSystem: _int(row['contra_sistema']),
        lastPlayedAt: row['ultima_partida'] == null
            ? null
            : DateTime.tryParse('${row['ultima_partida']}')?.toLocal(),
      );

  static MatchRecord? _matchFrom(Map<String, dynamic> row) {
    final id = row['id'];
    final playedAt = DateTime.tryParse('${row['jugada_en']}');
    final mode = switch (row['modalidad']) {
      'contra_sistema' => MatchMode.vsSystem,
      'local_1v1' => MatchMode.localOneVsOne,
      _ => null,
    };
    final outcome = switch (row['resultado']) {
      'victoria' => MatchOutcome.win,
      'derrota' => MatchOutcome.loss,
      'empate' => MatchOutcome.draw,
      _ => null,
    };
    if (id is! String || playedAt == null || mode == null || outcome == null) {
      return null;
    }
    return MatchRecord(
      id: id,
      mode: mode,
      difficulty: switch (row['dificultad']) {
        'facil' => MatchDifficulty.easy,
        'normal' => MatchDifficulty.normal,
        _ => null,
      },
      outcome: outcome,
      myTrophies: _int(row['trofeos']),
      opponentTrophies: 0,
      playedAt: playedAt.toLocal(),
      synced: true,
    );
  }
}
