import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Dice si la tablet tiene conexión a internet (RF-08).
///
/// Comprar sobres, canjear códigos y actualizar el catálogo la necesitan;
/// jugar, armar mazos y ver la colección no.
abstract interface class ConnectivityService {
  /// Si hay conexión ahora.
  Future<bool> isOnline();
}

/// Implementación real usando `connectivity_plus`, respetando el interruptor
/// de depuración [isSimulatedOffline].
class DeviceConnectivityService implements ConnectivityService {
  DeviceConnectivityService({
    Connectivity? connectivity,
    this.isSimulatedOffline = false,
  }) : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  /// Si está activo el interruptor de depuración "sin conexión".
  bool isSimulatedOffline;

  @override
  Future<bool> isOnline() async {
    if (isSimulatedOffline) return false;
    try {
      final results = await _connectivity.checkConnectivity();
      return results.any((result) => result != ConnectivityResult.none);
    } on MissingPluginException {
      // En entornos de test VM sin canal nativo disponible se asume conexión
      // salvo que esté activo [isSimulatedOffline].
      return true;
    }
  }
}

/// Implementación falsa para tests: siempre hay conexión, salvo que se apague
/// con [online] para probar el modo sin conexión.
class FakeConnectivityService implements ConnectivityService {
  /// Crea el servicio, con conexión por defecto.
  FakeConnectivityService({this.online = true});

  /// Si se simula que hay conexión.
  bool online;

  @override
  Future<bool> isOnline() async => online;
}

/// Servicio de conexión de la app. Los tests pueden reemplazarlo.
final connectivityServiceProvider = Provider<ConnectivityService>((ref) {
  final service = DeviceConnectivityService(
    isSimulatedOffline: ref.read(simulatedOfflineProvider),
  );
  ref.listen(
    simulatedOfflineProvider,
    (_, offline) => service.isSimulatedOffline = offline,
  );
  return service;
});

/// Interruptor de depuración para simular que no hay conexión. Solo se
/// muestra en builds de debug.
class SimulatedOfflineNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  /// Cambia entre con y sin conexión simulada.
  void set(bool offline) => state = offline;
}

/// Si el interruptor de depuración simula que no hay conexión.
final simulatedOfflineProvider =
    NotifierProvider<SimulatedOfflineNotifier, bool>(
      SimulatedOfflineNotifier.new,
    );

/// Si la app debe mostrar el interruptor de depuración de conexión.
bool get showConnectivitySwitch => kDebugMode;
