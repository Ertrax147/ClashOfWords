import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../auth/auth_providers.dart';
import '../../auth/domain/app_user.dart';
import '../../catalog/catalog_providers.dart';
import '../../catalog/domain/card_catalog.dart';
import '../../collection/collection_providers.dart';
import '../../collection/domain/collection.dart';
import '../../deck_builder/deck_providers.dart';
import '../../history/domain/match_record.dart';
import '../../match/presentation/match_controller.dart';
import '../domain/card_trade.dart';
import '../domain/match_fingerprint.dart';
import '../domain/trade_decks.dart';
import '../domain/versus_action.dart';
import '../domain/versus_message.dart';
import '../domain/versus_transport.dart';
import '../versus_providers.dart';
import 'versus_log.dart';
import 'versus_state.dart';

/// Lleva el 1 vs 1 local en esta tablet: el lobby, el desafío, la
/// confirmación de mazos, el inicio de la partida en las dos tablets y su
/// sincronización (RF-16, RF-17, CU-04).
///
/// El que desafía es el host y corre el motor como autoridad: valida cada
/// jugada, la aplica y la reenvía numerada con un resumen de la partida. El
/// desafiado es el cliente: propone sus jugadas y aplica, en orden, las que
/// el host le reenvía. Si su resumen no coincide, las tablets se
/// desincronizaron y la partida se cancela.
class VersusSession extends Notifier<VersusState> {
  /// Tiempo que se espera la respuesta a un desafío (CU-04, 3a).
  static const challengeTimeout = Duration(seconds: 30);

  /// Cada cuánto se envía un latido durante la partida (RF-18).
  static const heartbeatInterval = Duration(seconds: 2);

  /// Sin noticias del rival por este tiempo, la conexión se da por perdida.
  static const silenceTimeout = Duration(seconds: 6);

  /// Cuánto se espera que vuelva la conexión antes de cancelar (RF-18).
  static const reconnectWindow = Duration(seconds: 60);

  /// Conexión con la otra tablet. Se toma al crear la sesión para poder
  /// cerrarla al descartarla.
  late VersusTransport _transport;

  StreamSubscription<TransportEvent>? _subscription;
  Timer? _challengeTimer;
  Timer? _heartbeat;
  Timer? _pauseTimer;

  /// Reintento de búsqueda tras fallar una reconexión (RF-18). Se guarda
  /// para poder cancelarlo al salir o cortar la conexión.
  Timer? _retryTimer;

  /// Si la sesión ya se descartó (autoDispose). Evita leer o fijar [state]
  /// después de un `await` cuando el provider se descartó a mitad de una
  /// operación (R1/R4: evita `Ref._throwIfInvalidUsage`).
  bool _disposed = false;

  /// Cuándo llegó el último mensaje del rival.
  DateTime _lastHeard = DateTime.now();

  /// Nombre de usuario de esta tablet.
  String _username = 'Player';

  CardCatalog? _catalog;

  /// En el host, el número de la última jugada aplicada; en el cliente, el
  /// de la última que aplicó.
  int _seq = 0;

  /// Id de la partida en curso.
  String? _matchId;

  /// Jugadas que aplicó el host, para reenviarlas al reconectarse (RF-18).
  final List<AppliedMessage> _applied = [];

  /// Elección del ganador que llegó antes de que esta tablet abriera el
  /// intercambio.
  TradePickMessage? _pendingPick;

  /// Elección que envió esta tablet como ganadora, para reenviarla si la
  /// conexión se corta antes de la confirmación.
  TradePickMessage? _sentPick;

  @override
  VersusState build() {
    // Un provider autoDispose puede reconstruirse: se reinicia el flag antes
    // de nada para no arrancar como descartado (MEDIUM-03).
    _disposed = false;
    _transport = ref.watch(versusTransportProvider);
    ref.onDispose(_close);
    return const VersusState();
  }

  MatchController get _match => ref.read(matchControllerProvider.notifier);

  /// Agrega [text] al registro de la conexión que se ve en el lobby.
  void _log(String text) => ref.read(versusLogProvider.notifier).add(text);

  // ---------------------------------------------------------------------
  // Lobby (CU-04, pasos 1 a 4)
  // ---------------------------------------------------------------------

  /// Abre el lobby: pide los permisos y empieza a buscar tablets cercanas.
  Future<void> open() async {
    _username = switch (ref.read(sessionProvider).value) {
      Student(:final username) => username,
      _ => 'Player',
    };
    _log('Opening 1 vs 1 as "$_username"');
    _catalog = await ref.read(catalogProvider.future);
    // Si la sesión se descartó durante la carga del catálogo, no se toca
    // [state] (R4).
    if (_disposed) return;
    _subscription ??= _transport.events.listen(_onEvent);
    // Un fallo al pedir los permisos (por ejemplo, un `PlatformException`) no
    // debe salir de `open()`: el lobby queda `unavailable` con aviso
    // (SEC-T016-03, fail-closed).
    final bool granted;
    try {
      granted = await _transport.ensurePermissions();
    } on Object catch (error) {
      if (_disposed) return;
      _log('Could not ask for permissions: $error');
      state = _permissionsUnavailable;
      return;
    }
    if (!granted) {
      if (_disposed) return;
      _log('Some permissions were denied: not searching.');
      state = _permissionsUnavailable;
      return;
    }
    await _search();
  }

  /// Aviso del lobby cuando falta un permiso para buscar tablets (fail-closed).
  static const _permissionsUnavailable = VersusState(
    stage: VersusStage.unavailable,
    message:
        'Clash of Words needs the Bluetooth and Nearby devices permissions '
        'to find other tablets.',
  );

  /// Vuelve a buscar tablets cercanas (CU-04, 1a y 4a).
  Future<void> searchAgain() async {
    await _transport.disconnect();
    await _search(message: null);
  }

  Future<void> _search({String? message}) async {
    _challengeTimer?.cancel();
    state = VersusState(stage: VersusStage.searching, message: message);
    final SearchStatus status;
    try {
      status = await _transport.startSearching(PeerName(_username).toString());
    } on Object catch (error) {
      if (_disposed) return;
      _log('Search failed: $error');
      state = const VersusState(
        stage: VersusStage.unavailable,
        message: _turnOnRadios,
      );
      return;
    }
    // Si la sesión se descartó durante la búsqueda, no se toca [state] (R4).
    if (_disposed) return;
    if (state.stage != VersusStage.searching) return;
    // Si solo una mitad funciona, el lobby sigue: con anunciarse basta para
    // que otra tablet desafíe a esta, y con buscar, para desafiar.
    final problem = switch ((status.advertising, status.discovering)) {
      (true, true) => null,
      (true, false) =>
        'This tablet cannot look for others, but they can find and '
            'challenge it. $_turnOnRadios',
      (false, true) =>
        'Other tablets cannot find this one, but you can challenge them. '
            '$_turnOnRadios',
      (false, false) => _turnOnRadios,
    };
    if (problem != null) _log(problem);
    state = !status.advertising && !status.discovering
        ? const VersusState(
            stage: VersusStage.unavailable,
            message: _turnOnRadios,
          )
        : state.copyWith(message: problem ?? message);
  }

  static const _turnOnRadios =
      'Turn on Bluetooth, Wi-Fi and Location, then try again.';

  /// Desafía a [peer] (CU-04, paso 2).
  Future<void> challenge(NearbyPeer peer) async {
    if (state.stage != VersusStage.searching) return;
    state = state.copyWith(
      stage: VersusStage.challenging,
      target: peer,
      clear: {'message'},
    );
    _log('Challenging ${peer.username} (${peer.id})');
    _challengeTimer = Timer(challengeTimeout, () {
      if (state.stage == VersusStage.challenging) {
        _log('No answer from ${peer.username} after 30 s');
        unawaited(_backToLobby('${peer.username} did not answer.'));
      }
    });
    await _transport.challenge(peer.id, PeerName(_username).toString());
  }

  /// Acepta o rechaza el desafío recibido (CU-04, paso 3).
  Future<void> answer({required bool accept}) async {
    final incoming = state.incoming;
    if (state.stage != VersusStage.challenged || incoming == null) return;
    _log('${accept ? 'Accepting' : 'Rejecting'} ${incoming.username}');
    await _transport.answerChallenge(incoming.id, accept: accept);
    if (!accept) {
      state = state.copyWith(
        stage: VersusStage.searching,
        clear: {'incoming'},
      );
    }
  }

  /// Vuelve al lobby con [message], cortando cualquier conexión.
  Future<void> _backToLobby(String message) async {
    await _transport.disconnect();
    await _search(message: message);
  }

  // ---------------------------------------------------------------------
  // Mazos e inicio (CU-04, paso 5)
  // ---------------------------------------------------------------------

  /// Esta tablet confirma que juega con [deck].
  Future<void> confirmDeck(PlayerDeck deck) async {
    if (state.stage != VersusStage.deckSelection || state.myDeck != null) {
      return;
    }
    final offer = DeckOffer(
      cardIds: [for (final card in deck.cards) card.id],
      initialEffectId: deck.initialEffect.id,
    );
    state = state.copyWith(myDeck: offer);
    await _send(DeckMessage(offer));
    await _startIfReady();
  }

  /// El host empieza la partida cuando los dos confirmaron su mazo.
  Future<void> _startIfReady() async {
    final mine = state.myDeck;
    final theirs = state.rivalDeck;
    if (state.role != VersusRole.host || mine == null || theirs == null) {
      return;
    }
    final start = StartMessage(
      matchId: MatchRecord.newId(),
      seed: Random.secure().nextInt(1 << 32),
      hostDeck: mine,
      clientDeck: theirs,
    );
    await _send(start);
    _beginMatch(start);
  }

  /// Arma la partida de [start] en esta tablet.
  void _beginMatch(StartMessage start) {
    final catalog = _catalog!;
    final one = _deckOf(start.hostDeck);
    final two = _deckOf(start.clientDeck);
    if (one == null || two == null) {
      unawaited(
        _cancel(
          'The decks use cards this tablet does not know. Update the '
          'catalog on both tablets.',
        ),
      );
      return;
    }
    final local = state.role == VersusRole.host ? Player.one : Player.two;
    _seq = 0;
    _applied.clear();
    _pendingPick = null;
    _sentPick = null;
    _matchId = start.matchId;
    _match.startVersus(
      catalog,
      playerOne: one,
      playerTwo: two,
      seed: start.seed,
      local: local,
      matchId: start.matchId,
      rivalName: state.rival?.username ?? 'Opponent',
      onLocalAction: _onLocalAction,
    );
    state = state.copyWith(stage: VersusStage.playing, clear: {'message'});
    _startHeartbeat();
  }

  /// El mazo de [offer] con las cartas del catálogo, o `null` si alguna no
  /// existe en esta tablet o el mazo no cumple las reglas (RF-03).
  PlayerDeck? _deckOf(DeckOffer offer) {
    final catalog = _catalog!;
    final cards = <GameCard>[];
    for (final id in offer.cardIds) {
      final card = catalog.byId(id)?.card;
      if (card == null || card is InitialEffect) return null;
      cards.add(card);
    }
    final initial = catalog.byId(offer.initialEffectId)?.card;
    if (initial is! InitialEffect) return null;
    final issues = validateDeck(cards: cards, initialEffect: initial);
    return issues.isEmpty
        ? PlayerDeck(cards: cards, initialEffect: initial)
        : null;
  }

  // ---------------------------------------------------------------------
  // Sincronización de la partida (RF-17)
  // ---------------------------------------------------------------------

  bool get _isHost => state.role == VersusRole.host;

  /// Jugada que hizo el estudiante en esta tablet. El controlador ya
  /// comprobó que se puede hacer.
  String? _onLocalAction(VersusAction action) {
    if (state.stage != VersusStage.playing) return 'The match is paused.';
    if (_isHost) return _hostApply(action);
    unawaited(_send(IntentMessage(action)));
    return null;
  }

  /// El host aplica [action] y la reenvía al cliente. Si con ella los dos
  /// quedan listos, resuelve el Clash.
  String? _hostApply(VersusAction action) {
    final error = _match.applyVersusAction(action);
    if (error != null) return error;
    final match = ref.read(matchControllerProvider)!.match;
    final applied = AppliedMessage(
      seq: ++_seq,
      action: action,
      fingerprint: matchFingerprint(match),
    );
    _applied.add(applied);
    unawaited(_send(applied));
    final view = ref.read(matchControllerProvider)!;
    if (action is ReadyAction && view.ready.containsAll(Player.values)) {
      _hostApply(const ClashAction(Player.one));
    }
    return null;
  }

  /// El host recibe una jugada propuesta por el cliente.
  void _onIntent(VersusAction action) {
    if (!_isHost || state.stage != VersusStage.playing) return;
    if (action.actor != Player.two || action is ClashAction) {
      unawaited(_send(const RejectedMessage('That move is not yours.')));
      return;
    }
    final error = _hostApply(action);
    // Si los dos piden revelar a la vez, el segundo pedido sobra: no se
    // avisa.
    if (error != null && action is! RevealAction) {
      unawaited(_send(RejectedMessage(error)));
    }
  }

  /// El cliente aplica la jugada que el host aplicó.
  void _onApplied(AppliedMessage applied) {
    if (_isHost) return;
    if (applied.seq <= _seq) return;
    if (applied.seq != _seq + 1) {
      // Faltan jugadas: se piden desde la última que se aplicó.
      unawaited(_send(ResumeMessage(matchId: _matchId ?? '', lastSeq: _seq)));
      return;
    }
    final error = _match.applyVersusAction(applied.action);
    _seq = applied.seq;
    final match = ref.read(matchControllerProvider)?.match;
    if (error != null ||
        match == null ||
        matchFingerprint(match) != applied.fingerprint) {
      unawaited(
        _cancel('The tablets got out of sync. The match was cancelled.'),
      );
    }
  }

  /// El host reenvía las jugadas posteriores a [lastSeq].
  void _onResume(ResumeMessage resume) {
    if (!_isHost || resume.matchId != _matchId) return;
    for (final applied in _applied) {
      if (applied.seq > resume.lastSeq) unawaited(_send(applied));
    }
  }

  // ---------------------------------------------------------------------
  // Eventos de la conexión
  // ---------------------------------------------------------------------

  void _onEvent(TransportEvent event) {
    switch (event) {
      case TransportLog(:final text):
        _log(text);
      case PeerFound(:final peerId, :final name):
        _onPeerFound(peerId, PeerName.parse(name));
      case PeerLost(:final peerId):
        state = state.copyWith(
          peers: [
            for (final peer in state.peers)
              if (peer.id != peerId) peer,
          ],
        );
      case ChallengeReceived(:final peerId, :final name):
        _onChallenge(peerId, PeerName.parse(name));
      case PeerConnected(:final peerId):
        _onConnected(peerId);
      case ConnectionFailed(:final peerId, :final rejected):
        _onConnectionFailed(peerId, rejected: rejected);
      case PeerDisconnected(:final peerId):
        _onDisconnected(peerId);
      case MessageReceived(:final peerId, :final message):
        if (peerId == state.rival?.id) _onMessage(message);
    }
  }

  void _onPeerFound(String peerId, PeerName name) {
    if (state.stage == VersusStage.paused) {
      // El host vuelve a desafiar al mismo rival, que se anuncia con la
      // marca de la partida (RF-18).
      if (_isHost &&
          name.username == state.rival?.username &&
          name.matchTag == _matchTag) {
        state = state.copyWith(target: NearbyPeer(peerId, name.username));
        unawaited(
          _transport.challenge(peerId, PeerName(_username).toString()),
        );
      }
      return;
    }
    // En el lobby no se muestran tablets que esperan retomar una partida.
    if (name.matchTag != null) return;
    state = state.copyWith(
      peers: [
        for (final peer in state.peers)
          if (peer.id != peerId) peer,
        NearbyPeer(peerId, name.username),
      ],
    );
  }

  void _onChallenge(String peerId, PeerName name) {
    if (state.stage == VersusStage.paused &&
        !_isHost &&
        name.username == state.rival?.username) {
      // El host que se reconecta: se acepta sin preguntar (RF-18).
      state = state.copyWith(incoming: NearbyPeer(peerId, name.username));
      unawaited(_transport.answerChallenge(peerId, accept: true));
      return;
    }
    // Se aceptan desafíos aunque esta tablet no haya podido buscar: basta
    // con que se anuncie para que la otra la vea.
    final free =
        state.stage == VersusStage.searching ||
        state.stage == VersusStage.unavailable;
    if (!free) {
      // Ya está desafiando o jugando: el otro desafío se rechaza.
      _log(
        'Auto-rejected ${name.username}: this tablet is busy '
        '(${state.stage.name})',
      );
      unawaited(_transport.answerChallenge(peerId, accept: false));
      return;
    }
    _log('${name.username} challenges this tablet');
    state = state.copyWith(
      stage: VersusStage.challenged,
      incoming: NearbyPeer(peerId, name.username),
      clear: {'message'},
    );
  }

  void _onConnected(String peerId) {
    if (state.stage == VersusStage.paused) {
      _onReconnected(peerId);
      return;
    }
    final (role, peer) = switch (state.stage) {
      VersusStage.challenging when state.target?.id == peerId => (
        VersusRole.host,
        state.target!,
      ),
      VersusStage.challenged when state.incoming?.id == peerId => (
        VersusRole.client,
        state.incoming!,
      ),
      _ => (null, null),
    };
    if (role == null || peer == null) {
      // Una conexión que nadie espera (por ejemplo, un desafío que respondió
      // tarde) se corta.
      _log('Unexpected connection with $peerId in ${state.stage.name}: closed');
      unawaited(_transport.disconnect());
      return;
    }
    _log('Connected with ${peer.username} as ${role.name}');
    _challengeTimer?.cancel();
    unawaited(_transport.stopSearching());
    state = VersusState(
      stage: VersusStage.deckSelection,
      rival: peer,
      role: role,
    );
    unawaited(_send(HelloMessage(username: _username)));
  }

  void _onConnectionFailed(String peerId, {required bool rejected}) {
    if (state.stage == VersusStage.paused && _isHost) {
      // Al reconectarse, el host reintenta mientras dure la pausa: vuelve a
      // buscar, y al encontrar al rival lo desafía de nuevo.
      _log('Reconnection attempt failed: searching again');
      _retryTimer?.cancel();
      _retryTimer = Timer(const Duration(seconds: 2), () {
        // Si la pausa ya terminó (se cortó la conexión o el estudiante salió)
        // no se vuelve a buscar.
        if (_disposed || state.stage != VersusStage.paused) return;
        unawaited(_searchForReconnection());
      });
      return;
    }
    if (state.stage != VersusStage.challenging ||
        state.target?.id != peerId) {
      _log('Connection with $peerId failed in ${state.stage.name}: ignored');
      return;
    }
    final name = state.target!.username;
    _log(
      rejected
          ? '$name rejected the challenge (or Nearby reported REJECTED)'
          : 'Connection with $name failed',
    );
    unawaited(
      _backToLobby(
        rejected
            ? '$name rejected your challenge.'
            : 'Could not connect to $name. Try again.',
      ),
    );
  }

  /// Vuelve a buscar al rival tras fallar la reconexión (RF-18). Un error no
  /// detiene el reintento ni la cuenta regresiva (R3).
  Future<void> _searchForReconnection() async {
    try {
      await _transport.startSearching(PeerName(_username).toString());
    } on Object catch (error) {
      _log('Reconnection search failed: $error');
    }
  }

  void _onDisconnected(String peerId) {
    if (peerId != state.rival?.id) return;
    _log('Connection with the rival lost in ${state.stage.name}');
    switch (state.stage) {
      case VersusStage.deckSelection:
        unawaited(_backToLobby('The connection was lost. Try again.'));
      case VersusStage.playing || VersusStage.trade:
        unawaited(_pause());
      default:
        break;
    }
  }

  void _onMessage(VersusMessage message) {
    _lastHeard = DateTime.now();
    switch (message) {
      case PingMessage():
        unawaited(_send(const PongMessage()));
      case PongMessage():
        break;
      case HelloMessage(:final username, :final protocolVersion):
        if (protocolVersion != versusProtocolVersion) {
          unawaited(
            _cancel(
              'The other tablet has a different version of Clash of '
              'Words. Update both tablets.',
            ),
          );
          return;
        }
        final rival = state.rival;
        if (rival != null) {
          state = state.copyWith(rival: NearbyPeer(rival.id, username));
        }
      case DeckMessage(:final deck):
        if (state.stage != VersusStage.deckSelection) return;
        if (_deckOf(deck) == null) {
          unawaited(
            _cancel(
              "Your opponent's deck cannot be used on this tablet. Update "
              'the catalog on both tablets.',
            ),
          );
          return;
        }
        state = state.copyWith(rivalDeck: deck);
        unawaited(_startIfReady());
      case StartMessage():
        if (state.role == VersusRole.client &&
            state.stage == VersusStage.deckSelection) {
          _beginMatch(message);
        }
      case IntentMessage(:final action):
        _onIntent(action);
      case AppliedMessage():
        _onApplied(message);
      case RejectedMessage(:final reason):
        if (reason.isNotEmpty) state = state.copyWith(notice: reason);
      case ResumeMessage():
        _onResume(message);
      case TradePickMessage():
        unawaited(_onTradePick(message));
      case TradeDoneMessage():
        unawaited(_onTradeDone());
      case CancelMessage(:final reason):
        // Si el intercambio ya terminó, el rival solo salió: se deja el
        // resultado a la vista.
        if (state.trade?.done ?? false) {
          _heartbeat?.cancel();
          unawaited(_transport.disconnect());
          return;
        }
        unawaited(_endConnection(reason));
    }
  }

  // ---------------------------------------------------------------------
  // Desconexión (RF-18)
  // ---------------------------------------------------------------------

  /// Marca de la partida con que el cliente se anuncia al reconectarse.
  String? get _matchTag {
    final id = _matchId;
    return id == null ? null : PeerName.tagOf(id);
  }

  /// Envía latidos y, si el rival deja de responder, pausa la partida.
  void _startHeartbeat() {
    _heartbeat?.cancel();
    _lastHeard = DateTime.now();
    _heartbeat = Timer.periodic(heartbeatInterval, (_) {
      final stage = state.stage;
      if (stage != VersusStage.playing && stage != VersusStage.trade) return;
      if (DateTime.now().difference(_lastHeard) > silenceTimeout) {
        unawaited(_pause());
      } else {
        unawaited(_send(const PingMessage()));
      }
    });
  }

  /// Se perdió la conexión: la partida se pausa en las dos tablets y cada
  /// una busca a la otra durante [reconnectWindow]. El host vuelve a
  /// desafiar al cliente, que se anuncia con la marca de la partida.
  Future<void> _pause() async {
    // Si la sesión ya se descartó, no se toca [state] (R1).
    if (_disposed) return;
    final stage = state.stage;
    if (stage != VersusStage.playing && stage != VersusStage.trade) return;
    if (state.trade?.done ?? false) {
      // Ya no queda nada en juego: basta con cortar la conexión.
      _heartbeat?.cancel();
      await _transport.disconnect();
      return;
    }
    final seconds = reconnectWindow.inSeconds;
    state = state.copyWith(
      stage: VersusStage.paused,
      stageBeforePause: stage,
      pauseSecondsLeft: seconds,
    );
    _pauseTimer?.cancel();
    _pauseTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final left = (state.pauseSecondsLeft ?? 0) - 1;
      if (left <= 0) {
        timer.cancel();
        unawaited(
          _endConnection(
            'The connection was lost for more than '
            '${reconnectWindow.inSeconds} seconds. The match was cancelled '
            'without a trade or a result.',
          ),
        );
        return;
      }
      state = state.copyWith(pauseSecondsLeft: left);
    });
    // La conexión vieja puede seguir abierta sin responder: se corta y se
    // vuelve a buscar.
    await _transport.disconnect();
    // Si la sesión se descartó durante el `await`, no se lee [state] (R1).
    if (_disposed || state.stage != VersusStage.paused) return;
    final name = _isHost
        ? PeerName(_username)
        : PeerName(_username, _matchTag);
    try {
      await _transport.startSearching(name.toString());
    } on Object {
      // Se reintenta solo si el estudiante sale y vuelve a entrar; mientras,
      // corre la cuenta regresiva.
    }
  }

  /// Volvió la conexión con [peerId]: la partida sigue desde el mismo
  /// estado. El cliente pide las jugadas que se perdió.
  void _onReconnected(String peerId) {
    final rival = state.rival;
    if (rival == null) return;
    _pauseTimer?.cancel();
    _retryTimer?.cancel();
    unawaited(_transport.stopSearching());
    _lastHeard = DateTime.now();
    state = state.copyWith(
      stage: state.stageBeforePause ?? VersusStage.playing,
      rival: NearbyPeer(peerId, rival.username),
      clear: {'pause', 'target', 'incoming'},
    );
    if (!_isHost) {
      unawaited(_send(ResumeMessage(matchId: _matchId ?? '', lastSeq: _seq)));
    }
    _onResumedTrade();
  }

  /// Al reconectarse durante el intercambio, el ganador reenvía su elección
  /// si todavía no la confirmaron. El perdedor no la guarda dos veces.
  void _onResumedTrade() {
    final pick = _sentPick;
    final trade = state.trade;
    if (pick != null && trade != null && !trade.done) {
      unawaited(_send(pick));
    }
  }

  // ---------------------------------------------------------------------
  // Intercambio de cartas (RF-13, CU-07)
  // ---------------------------------------------------------------------

  /// La partida terminó y el estudiante pasa al intercambio.
  void openTrade() {
    final view = ref.read(matchControllerProvider);
    if (view == null || view.match.phase != MatchPhase.finished) return;
    if (state.stage != VersusStage.playing) return;
    final options = TradeOptions.of(view.match);
    state = state.copyWith(
      stage: VersusStage.trade,
      trade: TradeProgress(
        options: options,
        iWon: options.winner == view.localPlayer,
      ),
    );
    if (state.trade!.done) _match.recordVersusResult();
    if (_pendingPick case final pick?) {
      _pendingPick = null;
      unawaited(_onTradePick(pick));
    }
  }

  /// El ganador elige quedarse [keep] y entregar [give] (`null` si solo
  /// recibe).
  Future<String?> submitTrade(MatchCard keep, MatchCard? give) async {
    final trade = state.trade;
    final view = ref.read(matchControllerProvider);
    if (trade == null || view == null || !trade.iWon || trade.sent) {
      return null;
    }
    if (!trade.options.isValidPick(keep.id, give?.id)) {
      return trade.options.onlyReceives
          ? 'Choose the card you keep.'
          : 'Choose the card you keep and the card you give.';
    }
    final pick = TradePickMessage(keepCardId: keep.id, giveCardId: give?.id);
    _sentPick = pick;
    state = state.copyWith(trade: trade.copyWith(sent: true));
    await _send(pick);
    return null;
  }

  /// El perdedor recibe la elección del ganador, la guarda y la confirma.
  Future<void> _onTradePick(TradePickMessage pick) async {
    final trade = state.trade;
    if (trade == null) {
      // Esta tablet todavía no abrió el intercambio: se aplica al abrirlo.
      _pendingPick = pick;
      return;
    }
    if (trade.iWon) return;
    if (trade.record != null) {
      // Ya estaba guardada: el ganador no recibió la confirmación.
      await _send(const TradeDoneMessage());
      return;
    }
    if (!trade.options.isValidPick(pick.keepCardId, pick.giveCardId)) {
      await _cancel('The trade could not be completed.');
      return;
    }
    final (record, decks) = await _saveTrade(pick);
    state = state.copyWith(
      trade: trade.copyWith(
        record: record,
        decksToComplete: decks ?? const [],
        collectionUpdated: decks != null,
      ),
    );
    _match.recordVersusResult();
    await _send(const TradeDoneMessage());
  }

  /// El ganador recibe la confirmación y guarda su lado del intercambio.
  Future<void> _onTradeDone() async {
    final trade = state.trade;
    final pick = _sentPick;
    if (trade == null || !trade.iWon || pick == null || trade.record != null) {
      return;
    }
    final (record, decks) = await _saveTrade(pick);
    state = state.copyWith(
      trade: trade.copyWith(
        record: record,
        decksToComplete: decks ?? const [],
        collectionUpdated: decks != null,
      ),
    );
    _match.recordVersusResult();
  }

  /// Guarda el intercambio de [pick] en la tablet y mueve las cartas en la
  /// colección (CU-07, paso 5).
  ///
  /// Devuelve el intercambio y los nombres de los mazos que perdieron la
  /// carta entregada (CU-07 5a), o `null` en vez de los nombres si la
  /// colección no se pudo actualizar.
  Future<(TradeRecord, List<String>?)> _saveTrade(
    TradePickMessage pick,
  ) async {
    final view = ref.read(matchControllerProvider)!;
    final record = TradeRecord.fromPick(
      view.match,
      matchId: _matchId ?? '',
      local: view.localPlayer,
      opponent: state.rival?.username ?? 'Opponent',
      keepId: pick.keepCardId,
      giveId: pick.giveCardId,
    );
    try {
      await ref.read(tradeRepositoryProvider)?.record(record);
    } on Object {
      // Si no se puede guardar, el estudiante igual ve el resultado.
    }
    try {
      return (record, await _moveCards(record));
    } on Object catch (error) {
      _log('Could not update the collection: $error');
      return (record, null);
    }
  }

  /// Suma a la colección la carta recibida y quita la entregada. Con sesión
  /// de Supabase lo hace el servidor con `registrar-intercambio` (API-20) y
  /// la colección se vuelve a leer de la nube; en modo local se cambia la
  /// copia de la tablet. Los mazos que usaban la entregada se corrigen y se
  /// devuelven sus nombres, para avisar que hay que completarlos (RF-13,
  /// CU-07 5a).
  Future<List<String>> _moveCards(TradeRecord record) async {
    final user = ref.read(sessionProvider).value;
    if (user is! Student) return const [];
    final collection = await ref.read(collectionRepositoryProvider.future);
    final received = record.receivedCardId;
    final given = record.givenCardId;
    final registrar = ref.read(tradeRegistrarProvider);
    if (registrar != null) {
      // Si falla, la excepción llega a _saveTrade y la colección no cambia.
      await registrar.register(record, me: user.username);
    } else {
      if (received != null) {
        await collection.addCards([received], CardOrigin.trade);
      }
      if (given != null) await collection.removeCards([given]);
    }
    var names = const <String>[];
    if (given != null) {
      final decks = ref.read(deckRepositoryProvider);
      final affected = decksLosingCard(
        given,
        await decks.loadAll(),
        await collection.load(),
      );
      for (final deck in affected) {
        await decks.save(deck);
      }
      names = [
        for (final deck in affected)
          deck.name.isEmpty ? 'Unnamed deck' : deck.name,
      ];
    }
    _log(
      'Collection updated: ${received == null ? '' : '+$received'}'
      '${given == null ? '' : ', -$given'}'
      '${names.isEmpty ? '' : ' (decks to complete: ${names.join(', ')})'}',
    );
    ref
      ..invalidate(collectionProvider)
      ..invalidate(savedDecksProvider);
    return names;
  }

  // ---------------------------------------------------------------------
  // Salir y cancelar
  // ---------------------------------------------------------------------

  /// El estudiante sale del 1 vs 1. Si hay una partida, se cancela sin
  /// intercambio ni registro.
  Future<void> leave() async {
    _challengeTimer?.cancel();
    _heartbeat?.cancel();
    _pauseTimer?.cancel();
    _retryTimer?.cancel();
    if (state.rival != null) {
      // Después del intercambio no hay nada que cancelar, pero el aviso le
      // dice al rival que esta tablet salió.
      await _send(const CancelMessage('Your opponent left the match.'));
    }
    await _transport.disconnect();
    _match.endVersus();
    state = const VersusState();
  }

  /// Cancela con [reason], avisándole al rival.
  Future<void> _cancel(String reason) async {
    await _send(CancelMessage(reason));
    await _endConnection(reason);
  }

  /// Corta la conexión y muestra [reason].
  Future<void> _endConnection(String reason) async {
    _log('Ended: $reason');
    _challengeTimer?.cancel();
    _heartbeat?.cancel();
    _pauseTimer?.cancel();
    _retryTimer?.cancel();
    await _transport.disconnect();
    _match.endVersus();
    state = VersusState(stage: VersusStage.cancelled, message: reason);
  }

  Future<void> _send(VersusMessage message) async {
    final rival = state.rival;
    if (rival == null) return;
    try {
      await _transport.send(rival.id, message);
    } on Object {
      // Si no se pudo enviar, el latido nota la conexión caída (RF-18).
    }
  }

  void _close() {
    // Se descarta la sesión (autoDispose): a partir de aquí ninguna guarda
    // asíncrona debe leer ni fijar [state] (R1/R4).
    _disposed = true;
    _challengeTimer?.cancel();
    _heartbeat?.cancel();
    _pauseTimer?.cancel();
    _retryTimer?.cancel();
    unawaited(_subscription?.cancel());
    unawaited(_transport.disconnect());
  }
}
