import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/card_acquisition_record.dart';

/// Guarda en SharedPreferences el historial de sobres comprados y códigos
/// canjeados de un estudiante, separado por [username].
class LocalCardAcquisitionRepository {
  LocalCardAcquisitionRepository({required this.username});

  final String username;

  String get _key => 'card_acquisition_history_$username';

  Future<List<CardAcquisitionRecord>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return const [];
    final list = jsonDecode(raw) as List<dynamic>;
    final records = list
        .map((e) => CardAcquisitionRecord.fromJson(e as Map<String, dynamic>))
        .toList();
    records.sort((a, b) => b.obtainedAt.compareTo(a.obtainedAt));
    return records;
  }

  Future<void> add(CardAcquisitionRecord record) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await loadAll();
    final updated = [record, ...current];
    await prefs.setString(
      _key,
      jsonEncode(updated.map((r) => r.toJson()).toList()),
    );
  }
}
