import 'match_record.dart';

/// Dónde se guarda el historial de partidas del estudiante con la sesión
/// activa (RF-09, CU-13).
abstract interface class MatchHistoryRepository {
  /// Guarda [record]. Si ya existe uno con el mismo id, no hace nada.
  ///
  /// Después también irá a la cola de sincronización (API-18).
  Future<void> record(MatchRecord record);

  /// Las partidas del estudiante, de la más reciente a la más antigua.
  ///
  /// Después juntará las de la nube (API-19) con las locales sin enviar.
  Future<List<MatchRecord>> loadMine();
}
