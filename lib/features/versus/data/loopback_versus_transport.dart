import 'dart:async';

import '../domain/versus_message.dart';
import '../domain/versus_transport.dart';

/// [VersusTransport] en memoria que une dos extremos, para probar el
/// 1 vs 1 sin dos tablets.
///
/// Los mensajes pasan por su JSON, así que también prueban que el protocolo
/// se lee igual que se escribe. Con [dropConnection] se simula que la
/// conexión se cae (RF-18).
class LoopbackVersusTransport implements VersusTransport {
  LoopbackVersusTransport._(this.id);

  /// Crea dos extremos unidos, con ids [first] y [second].
  static (LoopbackVersusTransport, LoopbackVersusTransport) pair({
    String first = 'tablet-a',
    String second = 'tablet-b',
  }) {
    final a = LoopbackVersusTransport._(first);
    final b = LoopbackVersusTransport._(second);
    a._other = b;
    b._other = a;
    return (a, b);
  }

  /// Id con que el otro extremo ve a este.
  final String id;

  late final LoopbackVersusTransport _other;
  final _events = StreamController<TransportEvent>.broadcast();

  String? _name;
  bool _searching = false;
  bool _connected = false;

  /// Si los permisos se dan, para probar el rechazo.
  bool grantPermissions = true;

  /// Mensajes que envió este extremo, para revisarlos en los tests.
  final List<VersusMessage> sent = [];

  @override
  Stream<TransportEvent> get events => _events.stream;

  /// Si hay conexión con el otro extremo.
  bool get isConnected => _connected;

  @override
  Future<bool> ensurePermissions() async => grantPermissions;

  @override
  Future<SearchStatus> startSearching(String name) async {
    _name = name;
    _searching = true;
    if (_other._searching) {
      _emit(PeerFound(_other.id, _other._name!));
      _other._emit(PeerFound(id, name));
    }
    return const SearchStatus(advertising: true, discovering: true);
  }

  @override
  Future<void> stopSearching() async {
    if (_searching && _other._searching) _other._emit(PeerLost(id));
    _searching = false;
  }

  @override
  Future<void> challenge(String peerId, String name) async {
    if (peerId != _other.id || !_other._searching) {
      _emit(ConnectionFailed(peerId));
      return;
    }
    _other._emit(ChallengeReceived(id, name));
  }

  @override
  Future<void> answerChallenge(String peerId, {required bool accept}) async {
    if (!accept) {
      _other._emit(ConnectionFailed(id, rejected: true));
      return;
    }
    _connected = true;
    _other._connected = true;
    _emit(PeerConnected(_other.id));
    _other._emit(PeerConnected(id));
  }

  @override
  Future<void> send(String peerId, VersusMessage message) async {
    if (!_connected) return;
    sent.add(message);
    final copy = VersusMessage.decode(message.encode());
    _other._emit(MessageReceived(id, copy));
  }

  @override
  Future<void> disconnect() async {
    _searching = false;
    if (_connected) dropConnection();
  }

  /// Simula que se perdió la conexión: los dos extremos se enteran.
  void dropConnection() {
    if (!_connected) return;
    _connected = false;
    _other._connected = false;
    _emit(PeerDisconnected(_other.id));
    _other._emit(PeerDisconnected(id));
  }

  /// Cierra el extremo.
  Future<void> close() => _events.close();

  // Los eventos llegan después, como en Nearby, y no dentro de la llamada
  // que los provoca.
  void _emit(TransportEvent event) {
    scheduleMicrotask(() {
      if (!_events.isClosed) _events.add(event);
    });
  }
}
