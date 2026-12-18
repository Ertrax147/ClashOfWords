import 'dart:convert';

import 'versus_action.dart';

/// Versión del protocolo entre tablets. Dos tablets con versiones
/// distintas no juegan juntas.
const versusProtocolVersion = 1;

/// Un mensaje entre las dos tablets de una partida 1 vs 1 (RF-16, RF-17).
///
/// Viaja como JSON con un campo `type` y la versión `v` del protocolo.
sealed class VersusMessage {
  const VersusMessage();

  /// Nombre del tipo en el JSON.
  String get type;

  Map<String, Object?> _fields() => const {};

  /// Convierte el mensaje a JSON.
  Map<String, Object?> toJson() => {
    'type': type,
    'v': versusProtocolVersion,
    ..._fields(),
  };

  /// Convierte el mensaje al texto que se envía.
  String encode() => jsonEncode(toJson());

  /// Lee un mensaje de [text]. Lanza [FormatException] si no lo reconoce.
  static VersusMessage decode(String text) {
    final json = jsonDecode(text);
    if (json is! Map<String, Object?>) {
      throw const FormatException('A message must be a JSON object');
    }
    return fromJson(json);
  }

  /// Lee un mensaje de [json].
  static VersusMessage fromJson(Map<String, Object?> json) {
    return switch (json['type']) {
      'hello' => HelloMessage(
        username: json['username'] as String,
        protocolVersion: json['protocol'] as int,
      ),
      'deck' => DeckMessage(DeckOffer.fromJson(_map(json['deck']))),
      'start' => StartMessage(
        matchId: json['matchId'] as String,
        seed: json['seed'] as int,
        hostDeck: DeckOffer.fromJson(_map(json['hostDeck'])),
        clientDeck: DeckOffer.fromJson(_map(json['clientDeck'])),
      ),
      'intent' => IntentMessage(VersusAction.fromJson(_map(json['action']))),
      'applied' => AppliedMessage(
        seq: json['seq'] as int,
        action: VersusAction.fromJson(_map(json['action'])),
        fingerprint: json['fingerprint'] as int,
      ),
      'rejected' => RejectedMessage(json['reason'] as String),
      'resume' => ResumeMessage(
        matchId: json['matchId'] as String,
        lastSeq: json['lastSeq'] as int,
      ),
      'tradePick' => TradePickMessage(
        keepCardId: json['keep'] as int,
        giveCardId: json['give'] as int?,
      ),
      'tradeDone' => const TradeDoneMessage(),
      'ping' => const PingMessage(),
      'pong' => const PongMessage(),
      'cancel' => CancelMessage(json['reason'] as String),
      final other => throw FormatException('Unknown message $other'),
    };
  }
}

/// Primer mensaje de cada tablet al conectarse: quién es y qué versión del
/// protocolo usa.
final class HelloMessage extends VersusMessage {
  /// Crea el saludo de [username].
  const HelloMessage({
    required this.username,
    this.protocolVersion = versusProtocolVersion,
  });

  /// Nombre de usuario del estudiante (RNF-05: no hay otros datos).
  final String username;

  /// Versión del protocolo de la tablet que saluda.
  final int protocolVersion;

  @override
  String get type => 'hello';

  @override
  Map<String, Object?> _fields() => {
    'username': username,
    'protocol': protocolVersion,
  };
}

/// Mazo con que un jugador confirma que va a jugar (CU-04, paso 5).
final class DeckOffer {
  /// Crea el mazo con las cartas [cardIds] y el Initial Effect
  /// [initialEffectId].
  const DeckOffer({required this.cardIds, required this.initialEffectId});

  /// Lee el mazo de [json].
  factory DeckOffer.fromJson(Map<String, Object?> json) => DeckOffer(
    cardIds: [for (final id in json['cards'] as List) id as String],
    initialEffectId: json['initialEffect'] as String,
  );

  /// Ids de catálogo de las cartas, una por copia, en el orden del mazo.
  final List<String> cardIds;

  /// Id de catálogo del Initial Effect.
  final String initialEffectId;

  /// Convierte el mazo a JSON.
  Map<String, Object?> toJson() => {
    'cards': cardIds,
    'initialEffect': initialEffectId,
  };
}

/// Mazo confirmado de un jugador.
final class DeckMessage extends VersusMessage {
  /// Crea el mensaje con [deck].
  const DeckMessage(this.deck);

  /// Mazo confirmado.
  final DeckOffer deck;

  @override
  String get type => 'deck';

  @override
  Map<String, Object?> _fields() => {'deck': deck.toJson()};
}

/// El host empieza la partida: el cliente la arma igual, con la misma
/// semilla y los mismos mazos. El host es siempre `Player.one`.
final class StartMessage extends VersusMessage {
  /// Crea el mensaje de inicio.
  const StartMessage({
    required this.matchId,
    required this.seed,
    required this.hostDeck,
    required this.clientDeck,
  });

  /// Id único de la partida, para el historial y el intercambio.
  final String matchId;

  /// Semilla del azar de la partida.
  final int seed;

  /// Mazo del host (`Player.one`).
  final DeckOffer hostDeck;

  /// Mazo del cliente (`Player.two`).
  final DeckOffer clientDeck;

  @override
  String get type => 'start';

  @override
  Map<String, Object?> _fields() => {
    'matchId': matchId,
    'seed': seed,
    'hostDeck': hostDeck.toJson(),
    'clientDeck': clientDeck.toJson(),
  };
}

/// El cliente propone una jugada al host.
final class IntentMessage extends VersusMessage {
  /// Crea la propuesta de [action].
  const IntentMessage(this.action);

  /// Jugada propuesta.
  final VersusAction action;

  @override
  String get type => 'intent';

  @override
  Map<String, Object?> _fields() => {'action': action.toJson()};
}

/// El host aplicó una jugada: el cliente la aplica igual.
final class AppliedMessage extends VersusMessage {
  /// Crea el aviso de la jugada número [seq].
  const AppliedMessage({
    required this.seq,
    required this.action,
    required this.fingerprint,
  });

  /// Número de la jugada, desde 1, para aplicarlas en orden y reenviar las
  /// que falten al reconectarse.
  final int seq;

  /// Jugada aplicada.
  final VersusAction action;

  /// Resumen de la partida del host después de aplicarla.
  final int fingerprint;

  @override
  String get type => 'applied';

  @override
  Map<String, Object?> _fields() => {
    'seq': seq,
    'action': action.toJson(),
    'fingerprint': fingerprint,
  };
}

/// El host no aceptó la jugada que propuso el cliente.
final class RejectedMessage extends VersusMessage {
  /// Crea el rechazo con su [reason] en inglés, para el estudiante.
  const RejectedMessage(this.reason);

  /// Por qué no se aceptó.
  final String reason;

  @override
  String get type => 'rejected';

  @override
  Map<String, Object?> _fields() => {'reason': reason};
}

/// El cliente se reconectó y pide las jugadas posteriores a [lastSeq]
/// (RF-18).
final class ResumeMessage extends VersusMessage {
  /// Crea el pedido.
  const ResumeMessage({required this.matchId, required this.lastSeq});

  /// Partida que se retoma.
  final String matchId;

  /// Última jugada que el cliente aplicó.
  final int lastSeq;

  @override
  String get type => 'resume';

  @override
  Map<String, Object?> _fields() => {'matchId': matchId, 'lastSeq': lastSeq};
}

/// El ganador eligió el intercambio (RF-13, CU-07).
final class TradePickMessage extends VersusMessage {
  /// Crea la elección.
  const TradePickMessage({required this.keepCardId, this.giveCardId});

  /// Id de la carta del Trophy Stack del ganador que se queda.
  final int keepCardId;

  /// Id de la carta propia que entrega desde el Trophy Stack del perdedor, o
  /// `null` si no tiene ninguna ahí.
  final int? giveCardId;

  @override
  String get type => 'tradePick';

  @override
  Map<String, Object?> _fields() => {'keep': keepCardId, 'give': giveCardId};
}

/// El perdedor recibió y guardó el intercambio.
final class TradeDoneMessage extends VersusMessage {
  /// Crea el mensaje.
  const TradeDoneMessage();

  @override
  String get type => 'tradeDone';
}

/// Latido para notar una conexión caída (RF-18).
final class PingMessage extends VersusMessage {
  /// Crea el latido.
  const PingMessage();

  @override
  String get type => 'ping';
}

/// Respuesta a [PingMessage].
final class PongMessage extends VersusMessage {
  /// Crea la respuesta.
  const PongMessage();

  @override
  String get type => 'pong';
}

/// Una tablet termina la partida o la conexión antes de tiempo.
final class CancelMessage extends VersusMessage {
  /// Crea el aviso con su [reason] en inglés.
  const CancelMessage(this.reason);

  /// Por qué se canceló.
  final String reason;

  @override
  String get type => 'cancel';

  @override
  Map<String, Object?> _fields() => {'reason': reason};
}

Map<String, Object?> _map(Object? raw) => (raw as Map).cast<String, Object?>();
