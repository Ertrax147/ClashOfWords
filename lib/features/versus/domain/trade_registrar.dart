import 'card_trade.dart';

/// Registra en la nube el intercambio de cartas de un 1 vs 1 (API-20,
/// RF-13, CU-07). El servidor mueve las cartas de los dos estudiantes una
/// sola vez por partida, así que las dos tablets pueden enviarlo.
abstract interface class TradeRegistrar {
  /// Envía [record], visto desde el estudiante [me]. Lanza si el servidor
  /// no lo acepta o no responde.
  Future<void> register(TradeRecord record, {required String me});
}

/// Cuerpo de `registrar-intercambio` para [record], visto desde el
/// estudiante [me]. Es el mismo en las dos tablets: el ganador se queda con
/// `carta_ganada_id` y entrega `carta_entregada_id` (o nada).
///
/// Devuelve `null` si no hay intercambio que registrar (sin carta ganada o
/// sin id de partida).
Map<String, Object?>? tradePayload(TradeRecord record, {required String me}) {
  final kept = record.won ? record.receivedCardId : record.givenCardId;
  final given = record.won ? record.givenCardId : record.receivedCardId;
  if (kept == null || record.matchId.isEmpty) return null;
  return {
    'partida_id': record.matchId,
    'ganador_nombre_usuario': record.won ? me : record.opponent,
    'perdedor_nombre_usuario': record.won ? record.opponent : me,
    'carta_ganada_id': kept,
    'carta_entregada_id': given,
  };
}
