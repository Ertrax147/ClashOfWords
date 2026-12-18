import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:nearby_connections/nearby_connections.dart';
import 'package:permission_handler/permission_handler.dart';

import '../domain/versus_message.dart';
import '../domain/versus_transport.dart';

/// [VersusTransport] con Google Nearby Connections, sin internet (RF-16).
///
/// Usa `P2P_POINT_TO_POINT`: una sola conexión, la de mayor ancho de banda y
/// menor latencia que ofrece Nearby (RNF-02). Los mensajes viajan como
/// payloads de bytes con el JSON en UTF-8.
///
/// Cada paso queda en el registro ([TransportLog]) con lo que respondió
/// Nearby, para ver en la tablet qué falla sin conectarla por USB.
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

  @override
  Stream<TransportEvent> get events => _events.stream;

  @override
  Future<bool> ensurePermissions() async {
    // Permisos Bluetooth: Nearby los necesita para buscar y conectar desde
    // Android 12 (API 31). Si falta alguno, el lobby no busca y avisa
    // (fail-closed).
    final required = {
      'Bluetooth scan': Permission.bluetoothScan,
      'Bluetooth advertise': Permission.bluetoothAdvertise,
      'Bluetooth connect': Permission.bluetoothConnect,
    };
    final statuses = await required.values.toList().request();
    var ok = true;
    for (final entry in required.entries) {
      final status = statuses[entry.value];
      _log('Permission ${entry.key}: ${status?.name ?? 'unknown'}');
      // Un permiso que el manifiesto no declara para el nivel de API de esta
      // tablet (o que no tiene grupo) se informa como DENIED, **no** como
      // concedido; por eso el fail-closed solo cubre los permisos que el
      // manifiesto sí declara sin límite de versión.
      if (status == null || status.isDenied || status.isPermanentlyDenied) {
        ok = false;
      }
    }
    // El permiso de Wi-Fi cercano solo existe desde Android 13 (API 33): en
    // Android 12 y anteriores permission_handler_android lo informa como
    // DENIED aunque Nearby no lo necesite, así que dejarlo en el fail-closed
    // pondría el lobby `unavailable` en todo Android < 13 (SEC-T016-01). Se
    // pide como *mejor esfuerzo*: en Android 13+ si el estudiante lo rechaza,
    // Nearby falla al buscar y `_search()` deja el lobby `unavailable`
    // (fail-closed por el resultado de la búsqueda).
    final wifi = await Permission.nearbyWifiDevices.request();
    _log('Permission Nearby Wi-Fi devices: ${wifi.name}');
    // La ubicación solo la necesitan las tablets con Android 11 (API 30) o
    // anterior; desde Android 12 Nearby usa los permisos de Bluetooth cercano.
    // El manifiesto la acota a Android 12L (`maxSdkVersion=32`, SEC-T013-01),
    // así que en Android 13+ ya no se declara y este pedido no muestra
    // diálogo ni afecta al resultado. Se pide como *mejor esfuerzo* para dar
    // la opción donde sí hace falta, pero **no** entra en el fail-closed: si
    // en Android 11 o anterior se rechazara, Nearby falla al buscar y el lobby
    // lo avisa igualmente (`_search`). Determinarla por nivel de API exigiría
    // una dependencia nueva (device_info_plus) o código nativo, fuera del
    // alcance de T-016.
    final location = await Permission.location.request();
    _log('Permission Location: ${location.name}');
    final locationService = await Permission.location.serviceStatus;
    _log('Location service: ${locationService.name}');
    if (locationService == ServiceStatus.disabled) {
      _log(
        'Location is off: on Android 11 or older this tablet cannot look '
        'for others until it is turned on.',
      );
    }
    return ok;
  }

  @override
  Future<SearchStatus> startSearching(String name) async {
    // Si quedó algo corriendo de antes, Nearby responde "already
    // advertising/discovering": se detiene primero.
    await _stopQuietly();
    _log('Starting as "$name" (service $serviceId, P2P_POINT_TO_POINT)');
    final advertising = await _attempt(
      'Advertising',
      () => _nearby.startAdvertising(
        name,
        _strategy,
        serviceId: serviceId,
        onConnectionInitiated: _onInitiated,
        onConnectionResult: _onResult,
        onDisconnected: _onDisconnected,
      ),
    );
    final discovering = await _attempt(
      'Discovery',
      () => _nearby.startDiscovery(
        name,
        _strategy,
        serviceId: serviceId,
        onEndpointFound: (String? id, String? peerName, String? service) {
          _log('Found ${peerName ?? '?'} ($id, service $service)');
          if (id != null) _emit(PeerFound(id, peerName ?? ''));
        },
        onEndpointLost: (String? id) {
          _log('Lost $id');
          if (id != null) _emit(PeerLost(id));
        },
      ),
    );
    return SearchStatus(advertising: advertising, discovering: discovering);
  }

  @override
  Future<void> stopSearching() => _stopQuietly();

  @override
  Future<void> challenge(String peerId, String name) async {
    _outgoing.add(peerId);
    // Nearby recomienda dejar de buscar antes de pedir una conexión: buscar
    // ocupa la radio y hace fallar la conexión. Si el desafío falla, el
    // lobby vuelve a buscar.
    await _quietly('Stop discovery', _nearby.stopDiscovery);
    final requested = await _attempt(
      'Challenge request to $peerId',
      () => _nearby.requestConnection(
        name,
        peerId,
        onConnectionInitiated: _onInitiated,
        onConnectionResult: _onResult,
        onDisconnected: _onDisconnected,
      ),
    );
    if (!requested) {
      _outgoing.remove(peerId);
      _emit(ConnectionFailed(peerId));
    }
  }

  @override
  Future<void> answerChallenge(String peerId, {required bool accept}) async {
    if (accept) {
      await _accept(peerId);
    } else {
      await _attempt(
        'Reject $peerId',
        () => _nearby.rejectConnection(peerId),
      );
    }
  }

  @override
  Future<void> send(String peerId, VersusMessage message) async {
    if (!_connected.contains(peerId)) return;
    final bytes = Uint8List.fromList(utf8.encode(message.encode()));
    try {
      await _nearby.sendBytesPayload(peerId, bytes);
    } on Object catch (error) {
      _log('Send ${message.type} failed: ${_describe(error)}');
      rethrow;
    }
  }

  @override
  Future<void> disconnect() async {
    _connected.clear();
    _outgoing.clear();
    await _stopQuietly();
    await _quietly('Stop all endpoints', _nearby.stopAllEndpoints);
  }

  /// Nearby avisa de una conexión nueva a las dos tablets. Quien desafió la
  /// acepta enseguida; el desafiado decide ([answerChallenge]).
  void _onInitiated(String? id, ConnectionInfo info) {
    _log(
      'Connection initiated with ${info.endpointName} ($id): '
      '${info.isIncomingConnection ? 'incoming' : 'outgoing'}, '
      'token ${info.authenticationToken}',
    );
    if (id == null) return;
    if (_outgoing.contains(id) || !info.isIncomingConnection) {
      unawaited(_accept(id));
    } else {
      _emit(ChallengeReceived(id, info.endpointName));
    }
  }

  void _onResult(String? id, Status status) {
    _log('Connection result with $id: ${status.name}');
    if (id == null) return;
    final wasOutgoing = _outgoing.remove(id);
    if (status == Status.CONNECTED) {
      _connected.add(id);
      _emit(PeerConnected(id));
    } else if (wasOutgoing) {
      // Solo quien desafió se entera del rechazo; el desafiado ya lo sabe.
      _emit(ConnectionFailed(id, rejected: status == Status.REJECTED));
    }
  }

  void _onDisconnected(String? id) {
    _log('Disconnected from $id');
    if (id == null) return;
    if (_connected.remove(id)) _emit(PeerDisconnected(id));
  }

  Future<void> _accept(String id) async {
    final accepted = await _attempt(
      'Accept $id',
      () => _nearby.acceptConnection(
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
          } on Object catch (error) {
            // Un mensaje que no se entiende se ignora: el latido y el
            // resumen de la partida detectan si algo se perdió.
            _log('Unreadable message: ${_describe(error)}');
          }
        },
      ),
    );
    if (!accepted && _outgoing.remove(id)) _emit(ConnectionFailed(id));
  }

  /// Corre [action] de Nearby y registra si funcionó. Devuelve `false` si
  /// Nearby respondió `false` o lanzó un error (por ejemplo, un permiso que
  /// falta: el código viene en el mensaje).
  Future<bool> _attempt(String what, Future<bool> Function() action) async {
    try {
      final ok = await action();
      _log('$what: ${ok ? 'OK' : 'Nearby answered false'}');
      return ok;
    } on Object catch (error) {
      _log('$what failed: ${_describe(error)}');
      return false;
    }
  }

  /// Corre [action] sin que un error la detenga, registrándolo.
  Future<void> _quietly(String what, Future<void> Function() action) async {
    try {
      await action();
    } on Object catch (error) {
      _log('$what failed: ${_describe(error)}');
    }
  }

  Future<void> _stopQuietly() async {
    await _quietly('Stop advertising', _nearby.stopAdvertising);
    await _quietly('Stop discovery', _nearby.stopDiscovery);
  }

  static String _describe(Object error) => error is PlatformException
      ? '${error.code} ${error.message ?? ''}'.trim()
      : '$error';

  void _log(String text) => _emit(TransportLog(text));

  void _emit(TransportEvent event) {
    if (!_events.isClosed) _events.add(event);
  }
}
