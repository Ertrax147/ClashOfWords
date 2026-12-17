import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/api_error.dart';
import '../domain/shop_repository.dart';

/// Función que invoca una Edge Function de Supabase para la tienda.
/// Permite desacoplar la red en pruebas unitarias.
typedef ShopFunctionInvoker = Future<Map<String, dynamic>> Function(
  String functionName,
  Map<String, dynamic> body, {
  Map<String, String>? headers,
});

/// Tienda conectada a las Edge Functions `comprar-sobre` y `canjear-codigo`.
class SupabaseShopRepository implements ShopRepository {
  /// Crea el repositorio remoto de tienda.
  SupabaseShopRepository({
    required ShopRepository localFallback,
    ShopFunctionInvoker? invokeFunction,
    SupabaseClient? client,
  }) : _localFallback = localFallback,
       _invokeFunction = invokeFunction,
       _client = client;

  final ShopRepository _localFallback;
  final ShopFunctionInvoker? _invokeFunction;
  final SupabaseClient? _client;

  SupabaseClient get _supabase => _client ?? Supabase.instance.client;

  @override
  int get packPrice => _localFallback.packPrice;

  Future<Map<String, dynamic>> _callFunction(
    String functionName,
    Map<String, dynamic> body, {
    Map<String, String>? headers,
  }) async {
    final custom = _invokeFunction;
    if (custom != null) {
      return custom(functionName, body, headers: headers);
    }
    try {
      final response = await _supabase.functions.invoke(
        functionName,
        body: body,
        headers: headers,
      );
      final data = response.data;
      if (data is Map<String, dynamic>) return data;
      if (data is Map) return Map<String, dynamic>.from(data);
      return const {};
    } on FunctionException catch (e) {
      throw ApiError.fromBody(e.details, statusCode: e.status);
    }
  }

  ShopException _mapError(ApiError error) {
    return switch (error.codigo) {
      insufficientCoinsCode => const ShopException(insufficientCoinsCode),
      codeAlreadyRedeemedCode => const ShopException(codeAlreadyRedeemedCode),
      'CODE_NOT_FOUND' || 'CODE_EXHAUSTED' || codeLimitReachedCode =>
        const ShopException(codeLimitReachedCode),
      _ => const ShopException(serviceUnavailableCode),
    };
  }

  List<String> _extractCardIds(dynamic rawCartas) {
    if (rawCartas is! List) return const [];
    final ids = <String>[];
    for (final item in rawCartas) {
      if (item is Map && item['id'] is String) {
        ids.add(item['id'] as String);
      }
    }
    return ids;
  }

  @override
  Future<PackResult> buyPack({required String idempotencyKey}) async {
    try {
      final data = await _callFunction(
        'comprar-sobre',
        const {},
        headers: {'Idempotency-Key': idempotencyKey},
      );
      final coinsLeft = (data['coins_restantes'] as num?)?.toInt() ?? 0;
      return PackResult(
        cardIds: _extractCardIds(data['cartas']),
        coinsLeft: coinsLeft,
      );
    } on ApiError catch (e) {
      throw _mapError(e);
    } on ShopException {
      rethrow;
    } on Object {
      throw const ShopException(serviceUnavailableCode);
    }
  }

  @override
  Future<RedeemResult> redeemCode(String code) async {
    final normalized = code.trim().toUpperCase();
    try {
      final data = await _callFunction(
        'canjear-codigo',
        {'codigo': normalized},
      );
      if (data['tipo'] == 'coins') {
        final coins = (data['coins_ganadas'] as num?)?.toInt() ?? 0;
        final coinsLeft = (data['coins_totales'] as num?)?.toInt() ?? 0;
        return RedeemResult(coins: coins, cardIds: const [], coinsLeft: coinsLeft);
      }
      return RedeemResult(
        coins: 0,
        cardIds: _extractCardIds(data['cartas']),
        coinsLeft: (data['coins_totales'] as num?)?.toInt() ?? 0,
      );
    } on ApiError catch (e) {
      throw _mapError(e);
    } on ShopException {
      rethrow;
    } on Object {
      throw const ShopException(serviceUnavailableCode);
    }
  }
}
