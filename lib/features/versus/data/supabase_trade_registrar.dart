import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/api_error.dart';
import '../domain/card_trade.dart';
import '../domain/trade_registrar.dart';

/// Envía el intercambio a la Edge Function `registrar-intercambio`
/// (API-20, RF-13, CU-07).
class SupabaseTradeRegistrar implements TradeRegistrar {
  /// Crea el registrador.
  SupabaseTradeRegistrar({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;

  SupabaseClient get _supabase => _client ?? Supabase.instance.client;

  @override
  Future<void> register(TradeRecord record, {required String me}) async {
    final body = tradePayload(record, me: me);
    if (body == null) return;
    try {
      await _supabase.functions.invoke('registrar-intercambio', body: body);
    } on FunctionException catch (e) {
      throw ApiError.fromBody(e.details, statusCode: e.status);
    }
  }
}
