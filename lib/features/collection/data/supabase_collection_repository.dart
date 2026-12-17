import 'package:supabase_flutter/supabase_flutter.dart';

import '../../deck_builder/domain/saved_deck.dart';
import '../domain/collection.dart';
import '../domain/collection_repository.dart';

/// Colección conectada a la tabla `coleccion` de Supabase.
/// Mantiene un [localFallback] para tests o cuando no hay sesión remota.
class SupabaseCollectionRepository implements CollectionRepository {
  SupabaseCollectionRepository({
    required CollectionRepository localFallback,
    SupabaseClient? client,
  }) : _localFallback = localFallback,
       _client = client;

  final CollectionRepository _localFallback;
  final SupabaseClient? _client;

  SupabaseClient? get _resolvedClient {
    if (_client != null) return _client;
    try {
      return Supabase.instance.client;
    } on Object {
      return null;
    }
  }

  @override
  Future<Collection> load() async {
    final client = _resolvedClient;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) {
      return _localFallback.load();
    }

    try {
      final rows = await client
          .from('coleccion')
          .select('carta_id, cantidad')
          .eq('estudiante_id', userId);

      final copies = <String, Map<CardOrigin, int>>{};
      for (final row in (rows as List<dynamic>)) {
        final map = row as Map<String, dynamic>;
        final cardId = map['carta_id'] as String?;
        final cantidad = (map['cantidad'] as num?)?.toInt() ?? 0;
        if (cardId == null || cantidad <= 0) continue;
        copies[cardId] = {CardOrigin.pack: cantidad};
      }
      return Collection(copies: copies);
    } on Object {
      return _localFallback.load();
    }
  }

  @override
  Future<SavedDeck> grantStarterDeck() async {
    final deck = await _localFallback.grantStarterDeck();
    final client = _resolvedClient;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return deck;

    final conteo = <String, int>{};
    for (final entry in deck.copies.entries) {
      conteo[entry.key] = (conteo[entry.key] ?? 0) + entry.value;
    }
    if (deck.initialEffectId != null) {
      final id = deck.initialEffectId!;
      conteo[id] = (conteo[id] ?? 0) + 1;
    }

    for (final entry in conteo.entries) {
      final existente = await client
          .from('coleccion')
          .select('cantidad')
          .eq('estudiante_id', userId)
          .eq('carta_id', entry.key)
          .maybeSingle();

      if (existente != null) {
        final actual = (existente['cantidad'] as num?)?.toInt() ?? 0;
        await client
            .from('coleccion')
            .update({'cantidad': actual + entry.value})
            .eq('estudiante_id', userId)
            .eq('carta_id', entry.key);
      } else {
        await client.from('coleccion').insert({
          'estudiante_id': userId,
          'carta_id': entry.key,
          'cantidad': entry.value,
        });
      }
    }
    return deck;
  }

  @override
  Future<void> addCards(List<String> cardIds, CardOrigin origin) =>
      _localFallback.addCards(cardIds, origin);
}
