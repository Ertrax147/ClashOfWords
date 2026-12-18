import '../domain/card_trade.dart';
import '../domain/versus_message.dart';

/// Una tablet cercana que se anuncia en el lobby (CU-04, paso 1).
final class NearbyPeer {
  /// Crea la tablet [id] del estudiante [username].
  const NearbyPeer(this.id, this.username);

  /// Id que le dio la conexión.
  final String id;

  /// Nombre del estudiante.
  final String username;

  @override
  bool operator ==(Object other) =>
      other is NearbyPeer && other.id == id && other.username == username;

  @override
  int get hashCode => Object.hash(id, username);
}

/// Papel de la tablet en la partida: el host desafió y corre el motor; el
/// cliente propone jugadas y aplica las que el host acepta (RF-16).
enum VersusRole {
  /// Desafió; es `Player.one`.
  host,

  /// Aceptó el desafío; es `Player.two`.
  client,
}

/// En qué parte del 1 vs 1 está la tablet.
enum VersusStage {
  /// Todavía no se abrió el lobby.
  idle,

  /// Faltan permisos o la conexión no pudo empezar a buscar.
  unavailable,

  /// Buscando tablets cercanas.
  searching,

  /// Esperando que el rival acepte el desafío.
  challenging,

  /// Otro estudiante desafía a esta tablet.
  challenged,

  /// Conectados: cada uno confirma su mazo (CU-04, paso 5).
  deckSelection,

  /// Jugando.
  playing,

  /// Se perdió la conexión y se espera que vuelva (RF-18).
  paused,

  /// La partida terminó: intercambio de cartas (RF-13, CU-07).
  trade,

  /// La partida se canceló o se cortó la conexión.
  cancelled,
}

/// Estado del 1 vs 1 en esta tablet.
final class VersusState {
  /// Crea el estado.
  const VersusState({
    this.stage = VersusStage.idle,
    this.peers = const [],
    this.target,
    this.incoming,
    this.rival,
    this.role,
    this.message,
    this.myDeck,
    this.rivalDeck,
    this.pauseSecondsLeft,
    this.stageBeforePause,
    this.notice,
    this.noticeId = 0,
    this.trade,
  });

  /// Intercambio al terminar la partida, o `null` si todavía no termina.
  final TradeProgress? trade;

  /// Parte del 1 vs 1 en que está.
  final VersusStage stage;

  /// Tablets cercanas que se pueden desafiar.
  final List<NearbyPeer> peers;

  /// Tablet a la que esta desafió y aún no responde.
  final NearbyPeer? target;

  /// Tablet que desafía a esta.
  final NearbyPeer? incoming;

  /// Rival conectado.
  final NearbyPeer? rival;

  /// Papel de esta tablet, cuando ya hay conexión.
  final VersusRole? role;

  /// Aviso en inglés para el estudiante, o `null`.
  final String? message;

  /// Mazo que confirmó esta tablet.
  final DeckOffer? myDeck;

  /// Mazo que confirmó el rival.
  final DeckOffer? rivalDeck;

  /// Segundos que quedan para que vuelva la conexión (RF-18).
  final int? pauseSecondsLeft;

  /// Etapa a la que se vuelve cuando la conexión se recupera.
  final VersusStage? stageBeforePause;

  /// Aviso corto para mostrar una vez durante la partida, por ejemplo por
  /// qué el host no aceptó una jugada.
  final String? notice;

  /// Cambia con cada [notice] nuevo, para mostrarlo aunque se repita.
  final int noticeId;

  /// Copia el estado con los cambios dados. [clear] borra los campos que
  /// nombra (`target`, `incoming`, `message`, `pause`).
  VersusState copyWith({
    VersusStage? stage,
    List<NearbyPeer>? peers,
    NearbyPeer? target,
    NearbyPeer? incoming,
    NearbyPeer? rival,
    VersusRole? role,
    String? message,
    DeckOffer? myDeck,
    DeckOffer? rivalDeck,
    int? pauseSecondsLeft,
    VersusStage? stageBeforePause,
    String? notice,
    TradeProgress? trade,
    Set<String> clear = const {},
  }) => VersusState(
    stage: stage ?? this.stage,
    peers: peers ?? this.peers,
    target: clear.contains('target') ? null : target ?? this.target,
    incoming: clear.contains('incoming') ? null : incoming ?? this.incoming,
    rival: rival ?? this.rival,
    role: role ?? this.role,
    message: clear.contains('message') ? null : message ?? this.message,
    myDeck: myDeck ?? this.myDeck,
    rivalDeck: rivalDeck ?? this.rivalDeck,
    pauseSecondsLeft: clear.contains('pause')
        ? null
        : pauseSecondsLeft ?? this.pauseSecondsLeft,
    stageBeforePause: clear.contains('pause')
        ? null
        : stageBeforePause ?? this.stageBeforePause,
    notice: notice ?? this.notice,
    noticeId: notice == null ? noticeId : noticeId + 1,
    trade: trade ?? this.trade,
  );
}

/// Cómo va el intercambio de cartas en esta tablet (RF-13, CU-07).
final class TradeProgress {
  /// Crea el estado del intercambio.
  const TradeProgress({
    required this.options,
    required this.iWon,
    this.sent = false,
    this.record,
    this.decksToComplete = const [],
    this.collectionUpdated = true,
  });

  /// Qué puede elegir el ganador.
  final TradeOptions options;

  /// Si esta tablet ganó: es la que elige.
  final bool iWon;

  /// Si el ganador ya envió su elección.
  final bool sent;

  /// Intercambio guardado, cuando ya terminó.
  final TradeRecord? record;

  /// Nombres de los mazos que perdieron la carta entregada y hay que
  /// completar (CU-07 5a).
  final List<String> decksToComplete;

  /// Si las cartas se movieron en la colección. Es `false` si el servidor
  /// no aceptó el intercambio o no respondió.
  final bool collectionUpdated;

  /// Si ya no queda nada por hacer: hubo empate o el intercambio se guardó.
  bool get done => !options.hasTrade || record != null;

  /// Copia el estado con los cambios dados.
  TradeProgress copyWith({
    bool? sent,
    TradeRecord? record,
    List<String>? decksToComplete,
    bool? collectionUpdated,
  }) => TradeProgress(
    options: options,
    iWon: iWon,
    sent: sent ?? this.sent,
    record: record ?? this.record,
    decksToComplete: decksToComplete ?? this.decksToComplete,
    collectionUpdated: collectionUpdated ?? this.collectionUpdated,
  );
}
