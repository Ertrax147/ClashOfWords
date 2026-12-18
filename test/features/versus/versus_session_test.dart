import 'dart:async';
import 'dart:math';

import 'package:clash_of_words/features/auth/auth_providers.dart';
import 'package:clash_of_words/features/auth/domain/app_user.dart';
import 'package:clash_of_words/features/catalog/catalog_providers.dart';
import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/history/domain/match_record.dart';
import 'package:clash_of_words/features/history/history_providers.dart';
import 'package:clash_of_words/features/match/presentation/match_controller.dart';
import 'package:clash_of_words/features/versus/data/loopback_versus_transport.dart';
import 'package:clash_of_words/features/versus/domain/card_trade.dart';
import 'package:clash_of_words/features/versus/domain/match_fingerprint.dart';
import 'package:clash_of_words/features/versus/domain/versus_action.dart';
import 'package:clash_of_words/features/versus/domain/versus_message.dart';
import 'package:clash_of_words/features/versus/domain/versus_transport.dart';
import 'package:clash_of_words/features/versus/presentation/versus_session.dart';
import 'package:clash_of_words/features/versus/presentation/versus_state.dart';
import 'package:clash_of_words/features/versus/versus_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_engine/game_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../history/fake_match_history_repository.dart';

/// Sesión fija del estudiante [username].
class _FixedSession extends SessionController {
  _FixedSession(this.username);

  final String username;

  @override
  Future<AppUser?> build() async =>
      Student(id: 'id-$username', username: username, courseId: '');
}

/// Intercambios en memoria.
class _FakeTrades implements TradeRepository {
  final List<TradeRecord> records = [];

  @override
  Future<void> record(TradeRecord record) async {
    if (records.any((saved) => saved.matchId == record.matchId)) return;
    records.add(record);
  }

  @override
  Future<List<TradeRecord>> loadAll() async => [...records.reversed];
}

/// Una de las dos tablets del test.
class _Tablet {
  _Tablet(this.container, this.transport, this.history, this.trades, [this.probe]);

  final ProviderContainer container;
  final LoopbackVersusTransport transport;
  final FakeMatchHistoryRepository history;
  final _FakeTrades trades;

  /// Envuelve a [transport] cuando el test necesita contar búsquedas o
  /// inyectar eventos de conexión (RF-18).
  final _ProbeTransport? probe;

  /// Etapas por las que pasó la sesión, en orden.
  final List<VersusStage> stages = [];

  VersusState get session => container.read(versusSessionProvider);
  VersusSession get notifier => container.read(versusSessionProvider.notifier);
  MatchViewState? get view => container.read(matchControllerProvider);
  MatchController get controller =>
      container.read(matchControllerProvider.notifier);
}

/// Versión de [LoopbackVersusTransport] que cuenta las búsquedas y deja
/// inyectar eventos, para probar la reconexión (RF-18).
class _ProbeTransport implements VersusTransport {
  _ProbeTransport(this._inner) {
    _inner.events.listen(_events.add);
  }

  final LoopbackVersusTransport _inner;
  final _events = StreamController<TransportEvent>.broadcast();

  /// Cuántas veces se llamó a [startSearching].
  int searchCount = 0;

  /// Si se fija, [disconnect] se queda esperando a que se complete antes de
  /// cortar: deja descartar la sesión justo en medio de una operación
  /// asíncrona que luego vuelve a leer el estado (R1/R4).
  Completer<void>? disconnectGate;

  @override
  Stream<TransportEvent> get events => _events.stream;

  @override
  Future<bool> ensurePermissions() => _inner.ensurePermissions();

  @override
  Future<SearchStatus> startSearching(String name) {
    searchCount++;
    return _inner.startSearching(name);
  }

  @override
  Future<void> stopSearching() => _inner.stopSearching();

  @override
  Future<void> challenge(String peerId, String name) =>
      _inner.challenge(peerId, name);

  @override
  Future<void> answerChallenge(String peerId, {required bool accept}) =>
      _inner.answerChallenge(peerId, accept: accept);

  @override
  Future<void> send(String peerId, VersusMessage message) =>
      _inner.send(peerId, message);

  @override
  Future<void> disconnect() async {
    if (disconnectGate != null) await disconnectGate!.future;
    return _inner.disconnect();
  }

  /// Inyecta [event] como si lo hubiera emitido la conexión.
  void inject(TransportEvent event) => _events.add(event);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardCatalog catalog;

  setUpAll(() async {
    catalog = await AssetCatalogRepository().loadCatalog();
  });

  // El intercambio mueve las cartas en la colección y los mazos de la tablet.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<(_Tablet, _Tablet)> tablets({bool probeHost = false}) async {
    final (a, b) = LoopbackVersusTransport.pair();
    Future<_Tablet> tablet(
      LoopbackVersusTransport transport,
      String name, {
      _ProbeTransport? probe,
    }) async {
      final history = FakeMatchHistoryRepository();
      final trades = _FakeTrades();
      final container = ProviderContainer(
        overrides: [
          versusTransportProvider.overrideWithValue(probe ?? transport),
          catalogProvider.overrideWith((ref) => catalog),
          sessionProvider.overrideWith(() => _FixedSession(name)),
          matchHistoryRepositoryProvider.overrideWithValue(history),
          tradeRepositoryProvider.overrideWithValue(trades),
        ],
      );
      final tablet = _Tablet(container, transport, history, trades, probe);
      // La sesión se descarta sola si nadie la escucha.
      container.listen(versusSessionProvider, (previous, next) {
        if (previous?.stage != next.stage) tablet.stages.add(next.stage);
      });
      await container.read(sessionProvider.future);
      return tablet;
    }

    return (
      await tablet(a, 'ana', probe: probeHost ? _ProbeTransport(a) : null),
      await tablet(b, 'beto'),
    );
  }

  /// Deja que lleguen todos los mensajes pendientes.
  Future<void> flush(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
  }

  /// Conecta a [host] (desafía) con [client] (acepta).
  Future<void> connect(WidgetTester tester, _Tablet host, _Tablet client) async {
    await host.notifier.open();
    await client.notifier.open();
    await flush(tester);
    expect(host.session.peers.map((p) => p.username), ['beto']);
    await host.notifier.challenge(host.session.peers.single);
    await flush(tester);
    expect(client.session.stage, VersusStage.challenged);
    expect(client.session.incoming?.username, 'ana');
    await client.notifier.answer(accept: true);
    await flush(tester);
  }

  /// Conecta, confirma mazos al azar y empieza la partida.
  Future<void> start(WidgetTester tester, _Tablet host, _Tablet client) async {
    await connect(tester, host, client);
    final random = Random(5);
    await host.notifier.confirmDeck(randomDeck(catalog.activeCards, random));
    await client.notifier.confirmDeck(randomDeck(catalog.activeCards, random));
    await flush(tester);
  }

  /// Da por vistos los avisos y animaciones de [tablet].
  void skipEvents(_Tablet tablet) {
    while (tablet.view!.events.isNotEmpty) {
      tablet.controller.dismissEvent();
    }
    tablet.controller.finishMoves();
  }

  /// Juega la primera carta que [tablet] pueda jugar, si tiene alguna.
  void playFirstCard(_Tablet tablet) {
    final view = tablet.view!;
    for (final card in view.match.area(view.localPlayer).hand) {
      if (tablet.controller.playCard(card) == null) return;
    }
  }

  void expectInSync(_Tablet host, _Tablet client) {
    expect(
      matchFingerprint(client.view!.match),
      matchFingerprint(host.view!.match),
    );
  }

  /// Juega la partida hasta el final desde las dos tablets: cada una juega
  /// una carta si puede, avisa que está lista y nunca usa Commitment.
  Future<void> playToTheEnd(
    WidgetTester tester,
    _Tablet host,
    _Tablet client,
  ) async {
    for (var step = 0; step < 500; step++) {
      final match = host.view!.match;
      if (match.phase == MatchPhase.finished) return;
      switch (match.phase) {
        case MatchPhase.reveal:
          // Se turnan para revelar: cualquiera de los dos puede.
          (step.isEven ? host : client).controller.reveal();
        case MatchPhase.play:
          playFirstCard(client);
          await flush(tester);
          playFirstCard(host);
          await flush(tester);
          client.controller.clash();
          await flush(tester);
          host.controller.clash();
        case MatchPhase.afterClash:
          final loser = match.awaitingCommitment == Player.one ? host : client;
          loser.controller.declineCommitment();
        case MatchPhase.finished:
          return;
      }
      await flush(tester);
      skipEvents(host);
      skipEvents(client);
      expectInSync(host, client);
    }
    fail('The match did not finish.');
  }

  Future<void> dispose(WidgetTester tester, _Tablet a, _Tablet b) async {
    a.container.dispose();
    b.container.dispose();
    await flush(tester);
  }

  testWidgets('the challenger is the host and the match starts on both '
      'tablets (RF-16, CU-04)', (tester) async {
    final (host, client) = await tablets();
    await connect(tester, host, client);

    expect(host.session.stage, VersusStage.deckSelection);
    expect(host.session.role, VersusRole.host);
    expect(client.session.role, VersusRole.client);
    expect(host.session.rival?.username, 'beto');
    expect(client.session.rival?.username, 'ana');

    final random = Random(5);
    await host.notifier.confirmDeck(randomDeck(catalog.activeCards, random));
    await flush(tester);
    // El host espera el mazo del cliente.
    expect(host.session.stage, VersusStage.deckSelection);
    await client.notifier.confirmDeck(randomDeck(catalog.activeCards, random));
    await flush(tester);

    expect(host.session.stage, VersusStage.playing);
    expect(client.session.stage, VersusStage.playing);
    expect(host.view!.localPlayer, Player.one);
    expect(client.view!.localPlayer, Player.two);
    expect(host.view!.rivalName, 'beto');
    expectInSync(host, client);
    await dispose(tester, host, client);
  });

  testWidgets('a rejected challenge goes back to the list (CU-04, 3a)', (
    tester,
  ) async {
    final (host, client) = await tablets();
    await host.notifier.open();
    await client.notifier.open();
    await flush(tester);
    await host.notifier.challenge(host.session.peers.single);
    await flush(tester);
    await client.notifier.answer(accept: false);
    await flush(tester);

    expect(host.session.stage, VersusStage.searching);
    expect(host.session.message, 'beto rejected your challenge.');
    expect(client.session.stage, VersusStage.searching);
    await dispose(tester, host, client);
  });

  testWidgets('both tablets keep the same match until the end and the trade '
      'is saved on both (RF-17, RF-13)', (tester) async {
    final (host, client) = await tablets();
    await start(tester, host, client);
    await playToTheEnd(tester, host, client);

    expect(client.view!.match.phase, MatchPhase.finished);
    expectInSync(host, client);

    host.notifier.openTrade();
    client.notifier.openTrade();
    await flush(tester);
    final winner = host.view!.match.result.winner;
    if (winner == null) {
      // Empate: sin intercambio, y el resultado queda en el historial.
      expect(host.session.trade!.done, isTrue);
      expect(client.session.trade!.done, isTrue);
    } else {
      final (picker, other) = winner == Player.one
          ? (host, client)
          : (client, host);
      expect(picker.session.trade!.iWon, isTrue);
      expect(other.session.trade!.iWon, isFalse);
      final options = picker.session.trade!.options;
      final keep = options.keepOptions.first;
      final give = options.onlyReceives ? null : options.giveOptions.first;
      expect(await picker.notifier.submitTrade(keep, give), isNull);
      await flush(tester);

      final mine = picker.trades.records.single;
      final theirs = other.trades.records.single;
      expect(mine.won, isTrue);
      expect(theirs.won, isFalse);
      expect(mine.receivedCardId, keep.card.id);
      expect(theirs.givenCardId, keep.card.id);
      expect(mine.givenCardId, give?.card.id);
      expect(theirs.receivedCardId, give?.card.id);
      expect(mine.matchId, theirs.matchId);
    }
    await flush(tester);
    expect(host.history.records.single.mode, MatchMode.localOneVsOne);
    expect(client.history.records.single.mode, MatchMode.localOneVsOne);
    expect(
      host.history.records.single.myTrophies,
      client.history.records.single.opponentTrophies,
    );
    await dispose(tester, host, client);
  });

  testWidgets('the host rejects client moves that are not allowed or not '
      'theirs (RF-17)', (tester) async {
    final (host, client) = await tablets();
    await start(tester, host, client);
    final before = matchFingerprint(host.view!.match);
    final hostId = host.transport.id;

    // En la fase de revelar no se puede avisar que está listo. El cliente lo
    // envía directo, saltándose su propia comprobación.
    await client.transport.send(
      hostId,
      const IntentMessage(ReadyAction(Player.two)),
    );
    await flush(tester);
    expect(client.session.notice, 'You can only play cards during a Clash.');

    // Una jugada a nombre del host no se acepta.
    await client.transport.send(
      hostId,
      const IntentMessage(RevealAction(Player.one)),
    );
    await flush(tester);
    expect(client.session.notice, 'That move is not yours.');

    expect(matchFingerprint(host.view!.match), before);
    expect(host.view!.ready, isEmpty);
    expectInSync(host, client);
    await dispose(tester, host, client);
  });

  testWidgets('a lost connection pauses the match and it continues if it '
      'comes back within 60 seconds (RF-18)', (tester) async {
    final (host, client) = await tablets();
    await start(tester, host, client);
    host.controller.reveal();
    await flush(tester);
    skipEvents(host);
    skipEvents(client);

    host.transport.dropConnection();
    await flush(tester);

    // Las dos se pausaron, se volvieron a buscar y el host reconectó solo.
    expect(host.stages.last, VersusStage.playing);
    expect(host.stages, contains(VersusStage.paused));
    expect(client.stages, contains(VersusStage.paused));
    expect(client.session.stage, VersusStage.playing);
    expect(host.session.pauseSecondsLeft, isNull);
    expect(host.transport.isConnected, isTrue);
    expectInSync(host, client);

    // La partida sigue desde el mismo estado.
    host.controller.clash();
    client.controller.clash();
    await flush(tester);
    expectInSync(host, client);
    await dispose(tester, host, client);
  });

  testWidgets('if the connection does not come back in 60 seconds the match '
      'is cancelled without a trade or a result (RF-18)', (tester) async {
    final (host, client) = await tablets();
    await start(tester, host, client);
    // La tablet del cliente se apaga: no puede volver.
    host.transport.dropConnection();
    client.container.dispose();
    await flush(tester);

    expect(host.session.stage, VersusStage.paused);
    expect(host.session.pauseSecondsLeft, 60);
    await tester.pump(const Duration(seconds: 1));
    expect(host.session.pauseSecondsLeft, 59);
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(seconds: 1));
    }

    expect(host.session.stage, VersusStage.cancelled);
    expect(host.session.message, contains('without a trade or a result'));
    expect(host.view, isNull);
    expect(host.history.records, isEmpty);
    expect(host.trades.records, isEmpty);
    host.container.dispose();
    await flush(tester);
  });

  testWidgets('the host stops retrying the reconnection after leaving (RF-18)', (
    tester,
  ) async {
    final (host, client) = await tablets(probeHost: true);
    await start(tester, host, client);

    // Se corta la conexión y la tablet del cliente se apaga: el host queda
    // pausado y vuelve a buscar.
    host.transport.dropConnection();
    client.container.dispose();
    await flush(tester);
    expect(host.session.stage, VersusStage.paused);

    // El intento de reconexión falla: el host programa un reintento a 2 s.
    host.probe!.inject(const ConnectionFailed('tablet-b'));
    await flush(tester);
    final searchesWhilePaused = host.probe!.searchCount;

    // El estudiante sale antes de que venza el reintento.
    await host.notifier.leave();
    await flush(tester);
    expect(host.session.stage, VersusStage.idle);

    // Aunque pase el tiempo del reintento, no se vuelve a buscar.
    await tester.pump(const Duration(seconds: 2));
    await flush(tester);
    expect(host.probe!.searchCount, searchesWhilePaused);
    host.container.dispose();
    await flush(tester);
  });

  testWidgets('a pending reconnection retry does not fire on a disposed '
      'session (RF-18)', (tester) async {
    final (host, client) = await tablets(probeHost: true);
    await start(tester, host, client);

    host.transport.dropConnection();
    client.container.dispose();
    await flush(tester);
    expect(host.session.stage, VersusStage.paused);

    // Queda un reintento programado a 2 s.
    host.probe!.inject(const ConnectionFailed('tablet-b'));
    await flush(tester);
    final searchesWhilePaused = host.probe!.searchCount;

    // La sesión se descarta antes de que venza.
    host.container.dispose();
    await flush(tester);

    // Al vencer, el reintento no debe tocar una sesión ya descartada.
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(host.probe!.searchCount, searchesWhilePaused);
  });

  testWidgets('pausing does not read the state of a session disposed during '
      'the disconnect (R1/R4)', (tester) async {
    final (host, client) = await tablets(probeHost: true);
    await start(tester, host, client);

    // El `disconnect` de la pausa se queda retenido para poder descartar la
    // sesión justo en medio de `_pause()`.
    final gate = Completer<void>();
    host.probe!.disconnectGate = gate;

    // Se corta la conexión: `_pause()` arranca y se suspende en el `await`.
    host.transport.dropConnection();
    await flush(tester);
    expect(host.session.stage, VersusStage.paused);

    // La sesión se descarta mientras `_pause()` sigue esperando el gate.
    host.container.dispose();

    // Al soltar el gate, `_pause()` no debe leer el estado ya descartado
    // (sin la guarda de dispose lanzaría Ref._throwIfInvalidUsage).
    gate.complete();
    await flush(tester);

    client.container.dispose();
    await flush(tester);
  });
}
