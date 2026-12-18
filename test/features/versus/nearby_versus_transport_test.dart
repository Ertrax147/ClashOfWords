import 'package:clash_of_words/features/versus/data/nearby_versus_transport.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Valores enteros con que permission_handler envía cada permiso por su canal
/// (ver `Permission.values` de `permission_handler_platform_interface`).
const _location = 3;
const _bluetoothScan = 28;
const _bluetoothAdvertise = 29;
const _bluetoothConnect = 30;
const _nearbyWifiDevices = 31;

/// Valores del enum `PermissionStatus` / `ServiceStatus`.
const _denied = 0;
const _granted = 1;
const _serviceEnabled = 1;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Canal por el que permission_handler pide y consulta los permisos.
  const permissionsChannel = MethodChannel(
    'flutter.baseflow.com/permissions/methods',
  );
  // Nearby() se suscribe a este EventChannel al construirse.
  const eventsChannel = EventChannel('nearby_connections/events');

  late TestDefaultBinaryMessenger messenger;

  setUp(() {
    messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    // Nearby() escucha su EventChannel al instanciarse: se responde sin eventos.
    messenger.setMockStreamHandler(
      eventsChannel,
      MockStreamHandler.inline(onListen: (arguments, events) {}),
    );
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(permissionsChannel, null);
    messenger.setMockStreamHandler(eventsChannel, null);
  });

  /// Responde a permission_handler según [status] y da el servicio de
  /// ubicación por encendido.
  void answerPermissions(int Function(int permission) status) {
    messenger.setMockMethodCallHandler(permissionsChannel, (call) async {
      switch (call.method) {
        case 'requestPermissions':
          final asked = (call.arguments as List).cast<int>();
          return {
            for (final permission in asked) permission: status(permission),
          };
        case 'checkServiceStatus':
          return _serviceEnabled;
        default:
          return null;
      }
    });
  }

  test('a denied Nearby Wi-Fi permission does not make the lobby unavailable '
      '(SEC-T016-01)', () async {
    // Android 13+ (API 33) donde el estudiante rechaza el permiso de Wi-Fi
    // cercano; los permisos Bluetooth reales sí se conceden.
    answerPermissions(
      (permission) =>
          permission == _nearbyWifiDevices ? _denied : _granted,
    );
    final transport = NearbyVersusTransport();

    // `open()` deja el lobby `unavailable` solo cuando esto devuelve false, así
    // que un `nearbyWifiDevices` rechazado no debe cortar la búsqueda.
    expect(await transport.ensurePermissions(), isTrue);
  });

  test('a denied Bluetooth permission keeps the lobby unavailable '
      '(fail-closed)', () async {
    answerPermissions(
      (permission) => permission == _bluetoothScan ? _denied : _granted,
    );
    final transport = NearbyVersusTransport();

    expect(await transport.ensurePermissions(), isFalse);
  });

  test('granting every permission lets the lobby search', () async {
    answerPermissions((_) => _granted);
    final transport = NearbyVersusTransport();

    expect(await transport.ensurePermissions(), isTrue);
  });

  test('the bluetooth permissions are requested together and Wi-Fi separately',
      () async {
    final requests = <List<int>>[];
    messenger.setMockMethodCallHandler(permissionsChannel, (call) async {
      if (call.method == 'requestPermissions') {
        final asked = (call.arguments as List).cast<int>();
        requests.add(asked);
        return {for (final permission in asked) permission: _granted};
      }
      if (call.method == 'checkServiceStatus') return _serviceEnabled;
      return null;
    });
    final transport = NearbyVersusTransport();

    await transport.ensurePermissions();

    expect(requests, [
      [_bluetoothScan, _bluetoothAdvertise, _bluetoothConnect],
      [_nearbyWifiDevices],
      [_location],
    ]);
  });
}
