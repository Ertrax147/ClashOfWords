import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/api_error.dart';
import '../domain/match_history_repository.dart';
import '../domain/match_record.dart';
import 'local_match_history_repository.dart';

/// Envía partidas a una Edge Function y devuelve su respuesta. Permite
/// desacoplar la red en pruebas unitarias.
typedef MatchFunctionInvoker =
    Future<Map<String, dynamic>> Function(
      String functionName,
      Map<String, dynamic> body,
    );

/// Lee las filas de `registro_partida` del estudiante con sesión (API-19).
typedef RemoteMatchesLoader = Future<List<Map<String, dynamic>>> Function();

/// Historial de partidas conectado a Supabase (RF-09, RF-17, CU-13).
///
/// Cada partida se guarda primero en la tablet ([local]), así se puede jugar
/// sin internet. Después se envían las que faltan con `registrar-partidas`
/// (API-18, hasta 100 por envío) y se marcan como sincronizadas. El
/// historial junta las de la nube (API-19) con las locales sin enviar.
class SupabaseMatchHistoryRepository implements MatchHistoryRepository {
  /// Crea el repositorio.
  SupabaseMatchHistoryRepository({
    required LocalMatchHistoryRepository local,
    MatchFunctionInvoker? invokeFunction,
    RemoteMatchesLoader? loadRemote,
    SupabaseClient? client,
  }) : _local = local,
       _invokeFunction = invokeFunction,
       _loadRemote = loadRemote,
       _client = client;

  final LocalMatchHistoryRepository _local;
  final MatchFunctionInvoker? _invokeFunction;
  final RemoteMatchesLoader? _loadRemote;
  final SupabaseClient? _client;

  /// Máximo de partidas por envío (API-18).
  static const maxPerRequest = 100;

  SupabaseClient get _supabase => _client ?? Supabase.instance.client;

  @override
  Future<void> record(MatchRecord record) async {
    await _local.record(record);
    await syncPending();
  }

  @override
  Future<List<MatchRecord>> loadMine() async {
    await syncPending();
    final locals = await _local.loadMine();
    final List<MatchRecord> remote;
    try {
      remote = (await _fetchRemote())
          .map(_fromRow)
          .whereType<MatchRecord>()
          .toList();
    } on Object {
      // Sin conexión: se muestra lo que hay en la tablet.
      return locals;
    }
    final byId = <String, MatchRecord>{for (final r in remote) r.id: r};
    for (final record in locals) {
      // Las locales ya enviadas traen los trofeos del rival, que la nube no
      // guarda; las pendientes se muestran como "not synced yet".
      byId[record.id] = record.synced
          ? record
          : (byId.containsKey(record.id) ? _synced(record) : record);
    }
    final merged = byId.values.toList()
      ..sort((a, b) => b.playedAt.compareTo(a.playedAt));
    return merged;
  }

  /// Envía las partidas locales que todavía no llegan a la nube. Si falla
  /// (sin conexión, servidor caído), quedan pendientes para el próximo
  /// intento y no se lanza el error.
  Future<void> syncPending() async {
    try {
      final pending = (await _local.loadMine())
          .where((r) => !r.synced)
          .toList();
      for (var i = 0; i < pending.length; i += maxPerRequest) {
        final batch = pending.skip(i).take(maxPerRequest).toList();
        final data = await _call('registrar-partidas', {
          'partidas': [for (final r in batch) _toPayload(r)],
        });
        final done = <String>{
          ..._ids(data['aceptadas']),
          ..._ids(data['duplicadas']),
        };
        await _local.markSynced(done);
      }
    } on Object {
      // Se reintenta en el próximo registro o al abrir el historial.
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

  Future<List<Map<String, dynamic>>> _fetchRemote() async {
    final custom = _loadRemote;
    if (custom != null) return custom();
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return const [];
    final rows = await _supabase
        .from('registro_partida')
        .select('id, modalidad, dificultad, resultado, trofeos, jugada_en')
        .eq('estudiante_id', userId)
        .order('jugada_en', ascending: false)
        .limit(200);
    return [
      for (final row in rows as List<dynamic>)
        Map<String, dynamic>.from(row as Map),
    ];
  }

  static Iterable<String> _ids(Object? raw) =>
      raw is List ? raw.whereType<String>() : const <String>[];

  static MatchRecord _synced(MatchRecord r) => MatchRecord(
    id: r.id,
    mode: r.mode,
    difficulty: r.difficulty,
    outcome: r.outcome,
    myTrophies: r.myTrophies,
    opponentTrophies: r.opponentTrophies,
    playedAt: r.playedAt,
    synced: true,
  );

  static const _modes = {
    MatchMode.vsSystem: 'contra_sistema',
    MatchMode.localOneVsOne: 'local_1v1',
  };

  static const _difficulties = {
    MatchDifficulty.easy: 'facil',
    MatchDifficulty.normal: 'normal',
  };

  static const _outcomes = {
    MatchOutcome.win: 'victoria',
    MatchOutcome.loss: 'derrota',
    MatchOutcome.draw: 'empate',
  };

  static T? _decode<T>(Map<T, String> values, Object? raw) {
    for (final entry in values.entries) {
      if (entry.value == raw) return entry.key;
    }
    return null;
  }

  /// Cuerpo de una partida para API-18.
  static Map<String, dynamic> _toPayload(MatchRecord r) => {
    'id': r.id,
    'partida_id': r.id,
    'modalidad': _modes[r.mode],
    if (r.difficulty != null) 'dificultad': _difficulties[r.difficulty],
    'resultado': _outcomes[r.outcome],
    'trofeos': r.myTrophies,
    'jugada_en': r.playedAt.toUtc().toIso8601String(),
  };

  /// Una fila de `registro_partida` como [MatchRecord], o `null` si viene
  /// dañada. La nube no guarda los trofeos del rival: quedan en 0.
  static MatchRecord? _fromRow(Map<String, dynamic> row) {
    final id = row['id'];
    final mode = _decode(_modes, row['modalidad']);
    final outcome = _decode(_outcomes, row['resultado']);
    final playedAt = DateTime.tryParse('${row['jugada_en']}');
    if (id is! String || mode == null || outcome == null || playedAt == null) {
      return null;
    }
    return MatchRecord(
      id: id,
      mode: mode,
      difficulty: _decode(_difficulties, row['dificultad']),
      outcome: outcome,
      myTrophies: (row['trofeos'] as num?)?.toInt() ?? 0,
      opponentTrophies: 0,
      playedAt: playedAt.toLocal(),
      synced: true,
    );
  }
}
