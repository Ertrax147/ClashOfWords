import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/match_history_repository.dart';
import '../domain/match_record.dart';

/// Guarda el historial en la tablet con `shared_preferences`, separado por
/// [username] para que varios estudiantes puedan usar el mismo dispositivo
/// (RNF-05).
///
/// Los valores se guardan con los nombres del contrato de la API
/// (`contra_sistema`, `facil`, `victoria`...), para enviarlos tal cual
/// cuando exista la sincronización (API-18).
class LocalMatchHistoryRepository implements MatchHistoryRepository {
  /// Crea el repositorio para el estudiante [username].
  const LocalMatchHistoryRepository({required this.username});

  /// Nombre de usuario del estudiante dueño del historial.
  final String username;

  String get _key => 'match_history_$username';

  @override
  Future<void> record(MatchRecord record) async {
    final prefs = await SharedPreferences.getInstance();
    final stored = _read(prefs);
    if (stored.any((json) => json['id'] == record.id)) return;
    stored.add(_toJson(record));
    await prefs.setString(_key, jsonEncode(stored));
  }

  @override
  Future<List<MatchRecord>> loadMine() async {
    final prefs = await SharedPreferences.getInstance();
    final records = <MatchRecord>[];
    for (final json in _read(prefs)) {
      try {
        records.add(_fromJson(json));
      } on Object {
        // Un registro dañado se omite en vez de dejar el historial vacío.
      }
    }
    records.sort((a, b) => b.playedAt.compareTo(a.playedAt));
    return records;
  }

  /// Marca como enviadas a la nube (API-18) las partidas con esos [ids].
  Future<void> markSynced(Set<String> ids) async {
    if (ids.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final stored = _read(prefs);
    var changed = false;
    for (final json in stored) {
      if (ids.contains(json['id']) && json['sincronizada'] != true) {
        json['sincronizada'] = true;
        changed = true;
      }
    }
    if (changed) await prefs.setString(_key, jsonEncode(stored));
  }

  List<Map<String, dynamic>> _read(SharedPreferences prefs) {
    final raw = prefs.getString(_key);
    if (raw == null) return [];
    try {
      return [
        for (final item in jsonDecode(raw) as List<dynamic>)
          item as Map<String, dynamic>,
      ];
    } on Object {
      return [];
    }
  }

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

  static T _decode<T>(Map<T, String> values, Object? raw) =>
      values.entries.firstWhere((entry) => entry.value == raw).key;

  Map<String, dynamic> _toJson(MatchRecord record) => {
    'id': record.id,
    'modalidad': _modes[record.mode],
    'dificultad': _difficulties[record.difficulty],
    'resultado': _outcomes[record.outcome],
    'trofeos_propios': record.myTrophies,
    'trofeos_rival': record.opponentTrophies,
    'jugada_en': record.playedAt.toUtc().toIso8601String(),
    'sincronizada': record.synced,
  };

  MatchRecord _fromJson(Map<String, dynamic> json) => MatchRecord(
    id: json['id'] as String,
    mode: _decode(_modes, json['modalidad']),
    difficulty: json['dificultad'] == null
        ? null
        : _decode(_difficulties, json['dificultad']),
    outcome: _decode(_outcomes, json['resultado']),
    myTrophies: json['trofeos_propios'] as int,
    opponentTrophies: json['trofeos_rival'] as int,
    playedAt: DateTime.parse(json['jugada_en'] as String).toLocal(),
    synced: json['sincronizada'] as bool? ?? false,
  );
}
