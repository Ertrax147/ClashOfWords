import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/card_catalog.dart';
import '../domain/catalog_repository.dart';
import 'asset_catalog_repository.dart';
import 'models/card_model.dart';

/// Descarga el catálogo de cartas desde Supabase (API-04, API-05) usando
/// sincronización incremental por `actualizada_en`, manteniendo
/// `assets/catalog/cards.json` como base y respaldo sin conexión (RF-08).
class SupabaseCatalogRepository implements CatalogRepository {
  SupabaseCatalogRepository({
    required this.client,
    CatalogRepository? base,
    this.imageFolder = AssetCatalogRepository.imageFolder,
  }) : _base = base ?? AssetCatalogRepository();

  final SupabaseClient client;
  final CatalogRepository _base;
  final String imageFolder;

  static const _lastSyncKey = 'catalog_last_updated_at';
  static const _cachedRowsKey = 'catalog_remote_rows_cache';

  @override
  Future<CardCatalog> loadCatalog() async {
    final baseCatalog = await _base.loadCatalog();
    final prefs = await SharedPreferences.getInstance();

    Map<String, Map<String, dynamic>> remoteRows = _readCache(prefs);

    try {
      final lastSync = prefs.getString(_lastSyncKey);
      var query = client
          .from('carta')
          .select('*, carta_clase(clase(nombre))');

      if (lastSync != null && lastSync.isNotEmpty) {
        query = query.gt('actualizada_en', lastSync);
      }

      final response = await query.order('actualizada_en', ascending: true);
      final rows = List<Map<String, dynamic>>.from(response);

      String? newest = lastSync;
      for (final row in rows) {
        final id = row['id'] as String?;
        if (id != null) {
          remoteRows[id] = row;
        }
        final updatedAt = row['actualizada_en'] as String?;
        if (updatedAt != null &&
            (newest == null || updatedAt.compareTo(newest) > 0)) {
          newest = updatedAt;
        }
      }

      if (rows.isNotEmpty) {
        await prefs.setString(_cachedRowsKey, jsonEncode(remoteRows));
      }
      if (newest != null) {
        await prefs.setString(_lastSyncKey, newest);
      }
    } on Object {
      // Sin conexión o error temporal: se usa la caché local + catálogo base.
    }

    if (remoteRows.isEmpty) return baseCatalog;

    final entriesById = <String, CatalogEntry>{
      for (final entry in baseCatalog.entries) entry.card.id: entry,
    };

    for (final row in remoteRows.values) {
      final mapped = _mapRowToCardJson(row, entriesById[row['id']]);
      if (mapped == null) continue;
      try {
        final entry = CardModel.fromJson(mapped).toEntry(imageFolder);
        entriesById[entry.card.id] = entry;
      } on FormatException {
        // Si una fila remota trae un formato incompatible, se conserva la local.
      }
    }

    return CardCatalog(entriesById.values.toList());
  }

  /// API-05: Lista los nombres de las Class disponibles en el servidor.
  Future<List<String>> loadClasses() async {
    final response = await client
        .from('clase')
        .select('nombre')
        .order('nombre', ascending: true);
    return List<Map<String, dynamic>>.from(response)
        .map((r) => r['nombre'] as String)
        .toList();
  }

  Map<String, Map<String, dynamic>> _readCache(SharedPreferences prefs) {
    final raw = prefs.getString(_cachedRowsKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map(
        (k, v) => MapEntry(k, (v as Map).cast<String, dynamic>()),
      );
    } on Object {
      return {};
    }
  }

  Map<String, dynamic>? _mapRowToCardJson(
    Map<String, dynamic> row,
    CatalogEntry? existing,
  ) {
    final tipo = row['tipo'] as String?;
    final id = row['id'] as String?;
    final nombre = row['nombre'] as String?;
    if (tipo == null || id == null || nombre == null) return null;

    final clases = _extractClasses(row);
    final isInfinite = row['duracion_infinita'] as bool? ?? false;
    final duracion = isInfinite ? 'infinite' : row['duracion'];
    final isGrantedInfinite =
        row['duracion_otorgada_infinita'] as bool? ?? false;
    final duracionOtorgada =
        isGrantedInfinite ? 'infinite' : row['duracion_otorgada'];

    final baseType = switch (tipo) {
      'initial_effect' => 'initialEffect',
      _ => tipo,
    };

    if (baseType == 'initialEffect') {
      // Los Initial Effects no guardan su `kind` en BD; se hereda de la carta base.
      final existingCard = existing?.card;
      if (existingCard == null) return null;
      return {
        'id': id,
        'type': 'initialEffect',
        'name': nombre,
        'kind': existingCard.toString(),
        'active': row['activa'] as bool? ?? true,
      };
    }

    return {
      'id': id,
      'type': baseType,
      'name': nombre,
      'rarity': row['rareza'] ?? 'common',
      'active': row['activa'] as bool? ?? true,
      if (baseType == 'creature') ...{
        'class': clases.isNotEmpty ? clases.first : 'Wild',
        'power': row['power'] ?? 1,
        'duration': ?duracion,
        'abilities': row['habilidades'] ?? const [],
      },
      if (baseType == 'item') ...{
        'classes': clases,
        'powerBonus': row['power_bonus'] ?? 0,
        if (row['rareza_otorgada'] != null)
          'grantedRarity': row['rareza_otorgada'],
        'grantedDuration': ?duracionOtorgada,
      },
      if (baseType == 'effect') ...{
        'duration': duracion ?? 1,
        'abilities': row['habilidades'] ?? const [],
      },
    };
  }

  List<String> _extractClasses(Map<String, dynamic> row) {
    final rel = row['carta_clase'];
    if (rel is! List) return const [];
    final names = <String>[];
    for (final item in rel) {
      if (item is Map) {
        final clase = item['clase'];
        if (clase is Map && clase['nombre'] is String) {
          names.add(clase['nombre'] as String);
        }
      }
    }
    return names;
  }
}
