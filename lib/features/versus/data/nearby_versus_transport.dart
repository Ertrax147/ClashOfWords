import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:nearby_connections/nearby_connections.dart';
import 'package:permission_handler/permission_handler.dart';

import '../domain/versus_message.dart';
import '../domain/versus_transport.dart';

/// [VersusTransport] con Google Nearby Connections, sin internet (RF-16).
///
/// Usa `P2P_POINT_TO_POINT`: una sola conexión, la de mayor ancho de banda y
/// menor latencia que ofrece Nearby (RNF-02). Los mensajes viajan como
/// payloads de bytes con el JSON en UTF-8.
class NearbyVersusTransport implements VersusTransport {
  /// Crea la conexión.
  NearbyVersusTransport({Nearby? nearby}) : _nearby = nearby ?? Nearby();

  /// Identifica a la app ante Nearby: solo se ven tablets con la misma.
  static const serviceId = 'cl.ufro.clashofwords.versus';

  static const _strategy = Strategy.P2P_POINT_TO_POINT;

  final Nearby _nearby;
  final _events = StreamController<TransportEvent>.broadcast();

  /// Tablets con conexión hecha.
  final Set<String> _connected = {};

  /// Tablets que esta tablet desafió y todavía no responden.
  final Set<String> _outgoing = {};

  bool _searching = false;

  @override
  Stream<TransportEvent> get events => _events.stream;

  @override
  Future<bool> ensurePermissions() async {
    final statuses = await [
      Permission.location,
      Permission.bluetoothScan,
      Permission.bluetoothAdvertise,
      Permission.bluetoothConnect,
      Permission.nearbyWifiDevices,
    ].request();
    // En versiones de Android que no tienen un permiso, este se informa como
    // concedido; solo cuenta un rechazo real. Si el servicio de ubicación o
    // el Bluetooth están apagados, Nearby falla al anunciarse y el lobby lo
    // explica.
    return !statuses.values.any(
      (status) => status.isDenied || status.isPermanentlyDenied,
    );
  }

  @override
  Future<void> startSearching(String name) async {
    if (_searching) await stopSearching();
    _searching = true;
    await _nearby.startAdvertising(
      name,
      _strategy,
      serviceId: serviceId,
      onConnectionInitiated: _onInitiated,
      onConnectionResult: _onResult,
      onDisconnected: _onDisconnected,
    );
    await _nearby.startDiscovery(
      name,
      _strategy,
      serviceId: serviceId,
      onEndpointFound: (String? id, String? peerName, String? _) {
        if (id != null) _emit(PeerFound(id, peerName ?? ''));
      },
      onEndpointLost: (String? id) {
        if (id != null) _emit(PeerLost(id));
      },
    );
  }

  @override
  Future<void> stopSearching() async {
    _searching = false;
    await _nearby.stopAdvertising();
    await _nearby.stopDiscovery();
  }

  @override
  Future<void> challenge(String peerId, String name) async {
    _outgoing.add(peerId);
    try {
      await _nearby.requestConnection(
        name,
        peerId,
        onConnectionInitiated: _onInitiated,
        onConnectionResult: _onResult,
        onDisconnected: _onDisconnected,
      );
    } on Object {
      _outgoing.remove(peerId);
      _emit(ConnectionFailed(peerId));
    }
  }

  @override
  Future<void> answerChallenge(String peerId, {required bool accept}) async {
    if (accept) {
      await _accept(peerId);
    } else {
      await _nearby.rejectConnection(peerId);
    }
  }

  @override
  Future<void> send(String peerId, VersusMessage message) async {
    if (!_connected.contains(peerId)) return;
    final bytes = Uint8List.fromList(utf8.encode(message.encode()));
    await _nearby.sendBytesPayload(peerId, bytes);
  }

  @override
  Future<void> disconnect() async {
    _connected.clear();
    _outgoing.clear();
    if (_searching) await stopSearching();
    await _nearby.stopAllEndpoints();
  }

  /// Nearby avisa de una conexión nueva a las dos tablets. Quien desafió la
  /// acepta enseguida; el desafiado decide ([answerChallenge]).
  void _onInitiated(String? id, ConnectionInfo info) {
    if (id == null) return;
    if (_outgoing.contains(id) || !info.isIncomingConnection) {
      unawaited(_accept(id));
    } else {
      _emit(ChallengeReceived(id, info.endpointName));
    }
  }

  void _onResult(String? id, Status status) {
    if (id == null) return;
    final wasOutgoing = _outgoing.remove(id);
    if (status == Status.CONNECTED) {
      _connected.add(id);
      _emit(PeerConnected(id));
    } else {
      // Solo quien desafió se entera del rechazo; el desafiado ya lo sabe.
      if (wasOutgoing) {
        _emit(ConnectionFailed(id, rejected: status == Status.REJECTED));
      }
    }
  }

  void _onDisconnected(String? id) {
    if (id == null) return;
    if (_connected.remove(id)) _emit(PeerDisconnected(id));
  }

  Future<void> _accept(String id) => _nearby.acceptConnection(
    id,
    onPayLoadRecieved: (String? endpointId, Payload payload) {
      final bytes = payload.bytes;
      if (endpointId == null ||
          payload.type != PayloadType.BYTES ||
          bytes == null) {
        return;
      }
      try {
        final message = VersusMessage.decode(utf8.decode(bytes));
        _emit(MessageReceived(endpointId, message));
      } on Object {
        // Un mensaje que no se entiende se ignora: el latido y el resumen de
        // la partida detectan si algo se perdió.
      }
    },
  );

  void _emit(TransportEvent event) {
    if (!_events.isClosed) _events.add(event);
  }
}
