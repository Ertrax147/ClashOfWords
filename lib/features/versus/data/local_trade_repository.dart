import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/card_trade.dart';

/// Guarda los intercambios en la tablet con `shared_preferences`, separados
/// por [username] (RNF-05).
///
/// Es provisional: el registro en la nube (API-20) todavía no existe, y la
/// colección del estudiante no se modifica aquí (RF-13).
class LocalTradeRepository implements TradeRepository {
  /// Crea el repositorio del estudiante [username].
  const LocalTradeRepository({required this.username});

  /// Nombre de usuario del estudiante.
  final String username;

  String get _key => 'versus_trades_$username';

  @override
  Future<void> record(TradeRecord record) async {
    final prefs = await SharedPreferences.getInstance();
    final stored = _read(prefs);
    if (stored.any((json) => json['partida_id'] == record.matchId)) return;
    stored.add(record.toJson());
    await prefs.setString(_key, jsonEncode(stored));
  }

  @override
  Future<List<TradeRecord>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final records = <TradeRecord>[];
    for (final json in _read(prefs)) {
      try {
        records.add(TradeRecord.fromJson(json));
      } on Object {
        // Un registro dañado se omite.
      }
    }
    records.sort((a, b) => b.tradedAt.compareTo(a.tradedAt));
    return records;
  }

  List<Map<String, Object?>> _read(SharedPreferences prefs) {
    final raw = prefs.getString(_key);
    if (raw == null) return [];
    try {
      return [
        for (final item in jsonDecode(raw) as List<dynamic>)
          (item as Map).cast<String, Object?>(),
      ];
    } on Object {
      return [];
    }
  }
}
