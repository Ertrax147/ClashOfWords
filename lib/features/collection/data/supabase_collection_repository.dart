import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../deck_builder/domain/saved_deck.dart';
import '../domain/collection.dart';
import '../domain/collection_repository.dart';

/// Invoca una Edge Function de la colección. Permite probar sin red.
typedef CollectionFunctionInvoker =
    Future<Object?> Function(String functionName, Map<String, dynamic> body);

/// Colección conectada a la tabla `coleccion` de Supabase.
/// Mantiene un [localFallback] para tests o cuando no hay sesión remota.
class SupabaseCollectionRepository implements CollectionRepository {
  SupabaseCollectionRepository({
    required CollectionRepository localFallback,
    SupabaseClient? client,
    CollectionFunctionInvoker? invokeFunction,
  }) : _localFallback = localFallback,
       _client = client,
       _invokeFunction = invokeFunction;

  final CollectionRepository _localFallback;
  final SupabaseClient? _client;
  final CollectionFunctionInvoker? _invokeFunction;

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

  /// Entrega el mazo inicial (RF-11): lo arma el motor en la tablet y el
  /// servidor lo valida y lo suma a la colección con `entregar-mazo-inicial`
  /// (API-11). La colección no se escribe directo, porque RLS no lo permite.
  ///
  /// Si el servidor ya lo había entregado (por ejemplo, desde otra tablet),
  /// no se suma nada en la nube. Si la función falla, el mazo queda igual en
  /// la tablet y el menú sigue disponible: un error aquí no debe dejar al
  /// estudiante sin poder jugar.
  @override
  Future<SavedDeck> grantStarterDeck() async {
    final deck = await _localFallback.grantStarterDeck();
    final client = _resolvedClient;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return deck;

    final body = <String, dynamic>{
      'initial_effect_id': deck.initialEffectId,
      'cartas': [
        for (final entry in deck.copies.entries)
          {'carta_id': entry.key, 'cantidad': entry.value},
      ],
    };
    Object? data;
    try {
      final invoke = _invokeFunction;
      if (invoke != null) {
        data = await invoke('entregar-mazo-inicial', body);
      } else {
        data = (await client.functions.invoke(
          'entregar-mazo-inicial',
          body: body,
        )).data;
      }
    } on Object catch (error) {
      debugPrint('entregar-mazo-inicial failed: $error');
    }
    // El estudiante ya lo recibió (por ejemplo, antes de reinstalar la app
    // o en otra tablet): no se muestra otra vez el Starter Loot.
    if (data is Map && data['ya_entregado'] == true) {
      throw const StarterDeckAlreadyGranted();
    }
    return deck;
  }

  @override
  Future<void> addCards(List<String> cardIds, CardOrigin origin) =>
      _localFallback.addCards(cardIds, origin);

  /// Como [addCards], por ahora solo cambia la copia de la tablet: el
  /// intercambio en la nube espera la API-20.
  @override
  Future<void> removeCards(List<String> cardIds) =>
      _localFallback.removeCards(cardIds);
}
