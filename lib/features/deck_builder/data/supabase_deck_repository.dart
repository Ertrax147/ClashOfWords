import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/connectivity/connectivity_service.dart';
import '../../../core/supabase/api_error.dart';
import '../domain/deck_repository.dart';
import '../domain/saved_deck.dart';

/// Función que invoca una Edge Function de Supabase para mazos.
/// Permite desacoplar la red en pruebas unitarias.
typedef DeckFunctionInvoker = Future<Map<String, dynamic>> Function(
  String functionName,
  Map<String, dynamic> body,
);

/// Función que consulta los mazos del estudiante en Supabase.
/// Permite desacoplar la red en pruebas unitarias.
typedef DeckListFetcher = Future<List<Map<String, dynamic>>> Function(
  String userId,
);

/// Repositorio de mazos conectado a Supabase (API-12 y API-13).
///
/// Sin conexión o sin sesión remota, delega en [localFallback] para que la
/// cola de sincronización los envíe al reconectar (RF-08).
class SupabaseDeckRepository implements DeckRepository {
  /// Crea el repositorio remoto de mazos.
  SupabaseDeckRepository({
    required DeckRepository localFallback,
    ConnectivityService? connectivity,
    DeckListFetcher? fetchDecks,
    DeckFunctionInvoker? invokeFunction,
    String? Function()? currentUserId,
    SupabaseClient? client,
  }) : _localFallback = localFallback,
       _connectivity = connectivity ?? FakeConnectivityService(online: true),
       _fetchDecks = fetchDecks,
       _invokeFunction = invokeFunction,
       _currentUserId = currentUserId,
       _client = client;

  final DeckRepository _localFallback;
  final ConnectivityService _connectivity;
  final DeckListFetcher? _fetchDecks;
  final DeckFunctionInvoker? _invokeFunction;
  final String? Function()? _currentUserId;
  final SupabaseClient? _client;

  static final _uuidRegex = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  SupabaseClient? get _resolvedClient {
    if (_client != null) return _client;
    try {
      return Supabase.instance.client;
    } on Object {
      return null;
    }
  }

  String? get _resolvedUserId {
    final override = _currentUserId;
    if (override != null) return override();
    return _resolvedClient?.auth.currentUser?.id;
  }

  /// Garantiza que cualquier identificador de mazo (por ejemplo un timestamp
  /// generado localmente) tenga formato UUID válido para `public.mazo.id`.
  static String normalizeDeckId(String id) {
    final trimmed = id.trim();
    if (_uuidRegex.hasMatch(trimmed)) {
      return trimmed.toLowerCase();
    }
    final bytes = utf8.encode('clash_of_words_deck:$trimmed');
    var h1 = 0x811c9dc5;
    var h2 = 0x9e3779b9;
    var h3 = 0x85ebca6b;
    var h4 = 0xc2b2ae35;
    for (final b in bytes) {
      h1 = ((h1 ^ b) * 0x01000193) & 0xffffffff;
      h2 = ((h2 + b + 1) * 0x85ebca6b) & 0xffffffff;
      h3 = ((h3 ^ (b * 31)) * 0xc2b2ae35) & 0xffffffff;
      h4 = ((h4 + (b ^ 0x5a)) * 0x27d4eb2f) & 0xffffffff;
    }
    final raw = <int>[
      (h1 >> 24) & 0xff, (h1 >> 16) & 0xff, (h1 >> 8) & 0xff, h1 & 0xff,
      (h2 >> 24) & 0xff, (h2 >> 16) & 0xff, (h2 >> 8) & 0xff, h2 & 0xff,
      (h3 >> 24) & 0xff, (h3 >> 16) & 0xff, (h3 >> 8) & 0xff, h3 & 0xff,
      (h4 >> 24) & 0xff, (h4 >> 16) & 0xff, (h4 >> 8) & 0xff, h4 & 0xff,
    ];
    raw[6] = (raw[6] & 0x0f) | 0x40;
    raw[8] = (raw[8] & 0x3f) | 0x80;
    final hex = raw.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }

  Future<Map<String, dynamic>> _callFunction(
    String functionName,
    Map<String, dynamic> body,
  ) async {
    final custom = _invokeFunction;
    if (custom != null) return custom(functionName, body);
    final client = _resolvedClient;
    if (client == null) {
      throw StateError('SupabaseClient no disponible.');
    }
    try {
      final response = await client.functions.invoke(
        functionName,
        body: body,
        method: HttpMethod.put,
      );
      final data = response.data;
      if (data is Map<String, dynamic>) return data;
      if (data is Map) return Map<String, dynamic>.from(data);
      return const {};
    } on FunctionException catch (e) {
      throw ApiError.fromBody(e.details, statusCode: e.status);
    }
  }

  SavedDeck _deckFromRow(Map<String, dynamic> row) {
    final copies = <String, int>{};
    final rawCards = row['mazo_carta'];
    if (rawCards is List) {
      for (final item in rawCards) {
        if (item is Map) {
          final cardId = item['carta_id'] as String?;
          final count = (item['cantidad'] as num?)?.toInt() ?? 0;
          if (cardId != null && count > 0) {
            copies[cardId] = count;
          }
        }
      }
    }
    return SavedDeck(
      id: row['id'] as String,
      name: (row['nombre'] as String?) ?? '',
      copies: copies,
      initialEffectId: row['initial_effect_id'] as String?,
    );
  }

  @override
  Future<List<SavedDeck>> loadAll() async {
    final userId = _resolvedUserId;
    if (userId == null || !await _connectivity.isOnline()) {
      return _localFallback.loadAll();
    }

    try {
      final customFetch = _fetchDecks;
      final List<Map<String, dynamic>> rows;
      if (customFetch != null) {
        rows = await customFetch(userId);
      } else {
        final client = _resolvedClient;
        if (client == null) return await _localFallback.loadAll();
        final res = await client
            .from('mazo')
            .select(
              'id, nombre, initial_effect_id, activo, actualizado_en, '
              'mazo_carta(carta_id, cantidad)',
            )
            .eq('estudiante_id', userId)
            .order('actualizado_en', ascending: true);
        rows = (res as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
      return rows.map(_deckFromRow).toList();
    } on Object {
      return _localFallback.loadAll();
    }
  }

  @override
  Future<void> save(SavedDeck deck) async {
    final normalizedId = normalizeDeckId(deck.id);
    final normalizedDeck = SavedDeck(
      id: normalizedId,
      name: deck.name,
      copies: deck.copies,
      initialEffectId: deck.initialEffectId,
    );

    final userId = _resolvedUserId;
    if (userId == null || !await _connectivity.isOnline()) {
      await _localFallback.save(normalizedDeck);
      return;
    }

    final trimmedName = deck.name.trim();
    final body = <String, dynamic>{
      'id': normalizedId,
      'nombre': trimmedName.isEmpty ? 'My deck' : trimmedName,
      'initial_effect_id': deck.initialEffectId,
      'cartas': [
        for (final entry in deck.copies.entries)
          {'carta_id': entry.key, 'cantidad': entry.value},
      ],
    };

    try {
      await _callFunction('guardar-mazo', body);
      await _localFallback.save(normalizedDeck);
    } on ApiError catch (e) {
      if (e.codigo == deckRuleViolationCode) {
        final rule = e.detalles['regla'] as String?;
        throw DeckException(rule ?? e.codigo, e.mensaje);
      }
      if (e.statusCode != null &&
          e.statusCode! >= 400 &&
          e.statusCode! < 500) {
        throw DeckException(e.codigo, e.mensaje);
      }
      await _localFallback.save(normalizedDeck);
    } on DeckException {
      rethrow;
    } on Object {
      await _localFallback.save(normalizedDeck);
    }
  }

  @override
  Future<void> delete(String id) async {
    await _localFallback.delete(id);
    final normalizedId = normalizeDeckId(id);
    if (normalizedId != id) {
      await _localFallback.delete(normalizedId);
    }
  }

  @override
  Future<String?> loadActiveId() async {
    final localId = await _localFallback.loadActiveId();
    if (localId != null) return localId;

    final userId = _resolvedUserId;
    if (userId == null || !await _connectivity.isOnline()) return null;

    try {
      final customFetch = _fetchDecks;
      final List<Map<String, dynamic>> rows;
      if (customFetch != null) {
        rows = await customFetch(userId);
      } else {
        final client = _resolvedClient;
        if (client == null) return null;
        final res = await client
            .from('mazo')
            .select('id, activo')
            .eq('estudiante_id', userId)
            .eq('activo', true)
            .limit(1);
        rows = (res as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
      for (final row in rows) {
        if (row['activo'] == true && row['id'] is String) {
          return row['id'] as String;
        }
      }
    } on Object {
      return null;
    }
    return null;
  }

  @override
  Future<void> saveActiveId(String? id) =>
      _localFallback.saveActiveId(id == null ? null : normalizeDeckId(id));
}
