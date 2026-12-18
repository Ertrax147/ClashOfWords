import 'package:game_engine/game_engine.dart';

import 'versus_action.dart';

/// Qué puede elegir el ganador al terminar una partida 1 vs 1 (RF-13,
/// CU-07).
///
/// El ganador elige una carta de su Trophy Stack (son cartas del rival) para
/// quedársela y una de sus propias cartas que esté en el Trophy Stack del
/// rival para entregársela. Si no tiene ninguna ahí, solo recibe. Con empate
/// de trofeos no hay intercambio. El perdedor no elige nada.
final class TradeOptions {
  const TradeOptions._({
    required this.winner,
    required this.keepOptions,
    required this.giveOptions,
  });

  /// Opciones del intercambio de la partida terminada [match].
  factory TradeOptions.of(GameMatch match) {
    final winner = match.result.winner;
    if (winner == null) {
      return const TradeOptions._(
        winner: null,
        keepOptions: [],
        giveOptions: [],
      );
    }
    final loser = winner.opponent;
    return TradeOptions._(
      winner: winner,
      keepOptions: [
        for (final card in match.area(winner).trophyStack)
          if (card.owner == loser) card,
      ],
      giveOptions: [
        for (final card in match.area(loser).trophyStack)
          if (card.owner == winner) card,
      ],
    );
  }

  /// Ganador, o `null` si hubo empate de trofeos.
  final Player? winner;

  /// Cartas que el ganador puede quedarse.
  final List<MatchCard> keepOptions;

  /// Cartas propias que el ganador puede entregar. Vacía si solo recibe.
  final List<MatchCard> giveOptions;

  /// Si hay intercambio.
  bool get hasTrade => winner != null && keepOptions.isNotEmpty;

  /// Si el ganador solo recibe, porque no tiene cartas propias en el Trophy
  /// Stack del rival.
  bool get onlyReceives => giveOptions.isEmpty;

  /// Si [keepId] y [giveId] son una elección válida.
  bool isValidPick(int keepId, int? giveId) {
    if (!hasTrade) return false;
    if (!keepOptions.any((card) => card.id == keepId)) return false;
    return giveId == null
        ? onlyReceives
        : giveOptions.any((card) => card.id == giveId);
  }
}

/// Un intercambio hecho, visto por un estudiante (RF-13).
///
/// Se guarda en la tablet hasta que exista el registro de intercambios en
/// la nube (API-20, `POST /intercambios`); las cartas se nombran por su id
/// de catálogo.
final class TradeRecord {
  /// Crea el registro.
  const TradeRecord({
    required this.matchId,
    required this.opponent,
    required this.won,
    required this.receivedCardId,
    required this.givenCardId,
    required this.tradedAt,
    this.synced = false,
  });

  /// Arma el registro de [username] para la elección del ganador
  /// ([keepId], [giveId]) en [match].
  factory TradeRecord.fromPick(
    GameMatch match, {
    required String matchId,
    required Player local,
    required String opponent,
    required int keepId,
    required int? giveId,
    DateTime? at,
  }) {
    String? catalogId(int? id) =>
        id == null ? null : findMatchCard(match, id)?.card.id;
    final won = match.result.winner == local;
    return TradeRecord(
      matchId: matchId,
      opponent: opponent,
      won: won,
      // El ganador recibe la que se queda y entrega la suya; el perdedor, al
      // revés.
      receivedCardId: won ? catalogId(keepId) : catalogId(giveId),
      givenCardId: won ? catalogId(giveId) : catalogId(keepId),
      tradedAt: at ?? DateTime.now(),
    );
  }

  /// Lee el registro de [json].
  factory TradeRecord.fromJson(Map<String, Object?> json) => TradeRecord(
    matchId: json['partida_id'] as String,
    opponent: json['rival'] as String,
    won: json['gano'] as bool,
    receivedCardId: json['carta_recibida'] as String?,
    givenCardId: json['carta_entregada'] as String?,
    tradedAt: DateTime.parse(json['realizado_en'] as String).toLocal(),
    synced: json['sincronizado'] as bool? ?? false,
  );

  /// Id único de la partida. Evita registrar dos veces el mismo intercambio.
  final String matchId;

  /// Nombre del rival.
  final String opponent;

  /// Si este estudiante ganó la partida.
  final bool won;

  /// Carta que recibe este estudiante, o `null` si no recibe ninguna (el
  /// perdedor, cuando el ganador solo recibe).
  final String? receivedCardId;

  /// Carta que entrega este estudiante, o `null` si no entrega ninguna (el
  /// ganador, cuando solo recibe).
  final String? givenCardId;

  /// Cuándo se hizo.
  final DateTime tradedAt;

  /// Si ya se envió a la nube.
  final bool synced;

  /// Convierte el registro a JSON, con los nombres del contrato de la API.
  Map<String, Object?> toJson() => {
    'partida_id': matchId,
    'rival': opponent,
    'gano': won,
    'carta_recibida': receivedCardId,
    'carta_entregada': givenCardId,
    'realizado_en': tradedAt.toUtc().toIso8601String(),
    'sincronizado': synced,
  };
}

/// Intercambios guardados en la tablet (RF-13).
abstract interface class TradeRepository {
  /// Guarda [record], salvo que ya exista uno de la misma partida.
  Future<void> record(TradeRecord record);

  /// Intercambios guardados, del más reciente al más antiguo.
  Future<List<TradeRecord>> loadAll();
}
