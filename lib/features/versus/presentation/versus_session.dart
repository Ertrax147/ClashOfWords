import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../auth/auth_providers.dart';
import '../../auth/domain/app_user.dart';
import '../../catalog/catalog_providers.dart';
import '../../catalog/domain/card_catalog.dart';
import '../../history/domain/match_record.dart';
import '../../match/presentation/match_controller.dart';
import '../domain/versus_message.dart';
import '../domain/versus_transport.dart';
import '../versus_providers.dart';
import 'versus_state.dart';

/// Lleva el 1 vs 1 local en esta tablet: el lobby, el desafío, la
/// confirmación de mazos y el inicio de la partida en las dos tablets
/// (RF-16, CU-04).
///
/// El que desafía es el host y corre el motor; el desafiado es el cliente.
class VersusSession extends Notifier<VersusState> {
  /// Tiempo que se espera la respuesta a un desafío (CU-04, 3a).
  static const challengeTimeout = Duration(seconds: 30);

  /// Conexión con la otra tablet. Se toma al crear la sesión para poder
  /// cerrarla al descartarla.
  late VersusTransport _transport;

  StreamSubscription<TransportEvent>? _subscription;
  Timer? _challengeTimer;

  /// Nombre de usuario de esta tablet.
  String _username = 'Player';

  CardCatalog? _catalog;

  @override
  VersusState build() {
    _transport = ref.watch(versusTransportProvider);
    ref.onDispose(_close);
    return const VersusState();
  }

  MatchController get _match => ref.read(matchControllerProvider.notifier);

  // ---------------------------------------------------------------------
  // Lobby (CU-04, pasos 1 a 4)
  // ---------------------------------------------------------------------

  /// Abre el lobby: pide los permisos y empieza a buscar tablets cercanas.
  Future<void> open() async {
    _username = switch (ref.read(sessionProvider).value) {
      Student(:final username) => username,
      _ => 'Player',
    };
    _catalog = await ref.read(catalogProvider.future);
    _subscription ??= _transport.events.listen(_onEvent);
    if (!await _transport.ensurePermissions()) {
      state = const VersusState(
        stage: VersusStage.unavailable,
        message:
            'Clash of Words needs the Nearby devices and Location '
            'permissions to find other tablets.',
      );
      return;
    }
    await _search();
  }

  /// Vuelve a buscar tablets cercanas (CU-04, 1a y 4a).
  Future<void> searchAgain() async {
    await _transport.disconnect();
    await _search(message: null);
  }

  Future<void> _search({String? message}) async {
    _challengeTimer?.cancel();
    state = VersusState(stage: VersusStage.searching, message: message);
    try {
      await _transport.startSearching(PeerName(_username).toString());
    } on Object {
      state = const VersusState(
        stage: VersusStage.unavailable,
        message:
            'Could not search for tablets. Turn on Bluetooth, Wi-Fi and '
            'Location, then try again.',
      );
    }
  }

  /// Desafía a [peer] (CU-04, paso 2).
  Future<void> challenge(NearbyPeer peer) async {
    if (state.stage != VersusStage.searching) return;
    state = state.copyWith(
      stage: VersusStage.challenging,
      target: peer,
      clear: {'message'},
    );
    _challengeTimer = Timer(challengeTimeout, () {
      if (state.stage == VersusStage.challenging) {
        unawaited(_backToLobby('${peer.username} did not answer.'));
      }
    });
    await _transport.challenge(peer.id, PeerName(_username).toString());
  }

  /// Acepta o rechaza el desafío recibido (CU-04, paso 3).
  Future<void> answer({required bool accept}) async {
    final incoming = state.incoming;
    if (state.stage != VersusStage.challenged || incoming == null) return;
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
    _match.startVersus(
      catalog,
      playerOne: one,
      playerTwo: two,
      seed: start.seed,
      local: local,
      matchId: start.matchId,
      rivalName: state.rival?.username ?? 'Opponent',
    );
    state = state.copyWith(stage: VersusStage.playing, clear: {'message'});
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
  // Eventos de la conexión
  // ---------------------------------------------------------------------

  void _onEvent(TransportEvent event) {
    switch (event) {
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
    if (state.stage != VersusStage.searching) {
      // Ya está desafiando o jugando: el otro desafío se rechaza.
      unawaited(_transport.answerChallenge(peerId, accept: false));
      return;
    }
    state = state.copyWith(
      stage: VersusStage.challenged,
      incoming: NearbyPeer(peerId, name.username),
      clear: {'message'},
    );
  }

  void _onConnected(String peerId) {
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
      unawaited(_transport.disconnect());
      return;
    }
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
    if (state.stage != VersusStage.challenging ||
        state.target?.id != peerId) {
      return;
    }
    final name = state.target!.username;
    unawaited(
      _backToLobby(
        rejected
            ? '$name rejected your challenge.'
            : 'Could not connect to $name. Try again.',
      ),
    );
  }

  void _onDisconnected(String peerId) {
    if (peerId != state.rival?.id) return;
    if (state.stage == VersusStage.deckSelection) {
      unawaited(_backToLobby('The connection was lost. Try again.'));
    }
  }

  void _onMessage(VersusMessage message) {
    switch (message) {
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
      case CancelMessage(:final reason):
        unawaited(_endConnection(reason));
      default:
        break;
    }
  }

  // ---------------------------------------------------------------------
  // Salir y cancelar
  // ---------------------------------------------------------------------

  /// El estudiante sale del 1 vs 1. Si hay una partida, se cancela sin
  /// intercambio ni registro.
  Future<void> leave() async {
    if (state.rival != null) {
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
    _challengeTimer?.cancel();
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
    _challengeTimer?.cancel();
    unawaited(_subscription?.cancel());
    unawaited(_transport.disconnect());
  }
}
