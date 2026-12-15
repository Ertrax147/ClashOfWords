import 'reward_code.dart';
import 'reward_spec.dart';

/// Código de [RewardCodeException] cuando la recompensa o el número de
/// cuentas no es mayor que cero (CU-15, flujo alternativo 5a).
const validationErrorCode = 'VALIDATION_ERROR';

/// Código local de [RewardCodeException] cuando la tablet no pudo guardar los
/// códigos. No forma parte del contrato HTTP: existe para no silenciar un
/// fallo de `SharedPreferences` (mismo criterio que el roster de CU-14).
const storageErrorCode = 'STORAGE_ERROR';

/// Error al generar o listar códigos de recompensa, con un código estable
/// para traducirlo en la interfaz (RF-07, CU-15).
class RewardCodeException implements Exception {
  /// Crea el error con su [code].
  const RewardCodeException(this.code);

  /// Código del error, por ejemplo [validationErrorCode].
  final String code;

  @override
  String toString() => 'RewardCodeException($code)';
}

/// Códigos de recompensa del profesor (RF-07, CU-15).
///
/// Hoy la implementación es local y sin conexión; cuando exista Supabase,
/// esto pasará por la API de recompensas. La tienda del estudiante (CU-12)
/// canjeará los códigos creados acá.
abstract interface class RewardCodeRepository {
  /// Genera un código único para [spec].
  ///
  /// Lanza [RewardCodeException] con [validationErrorCode] si [spec] tiene una
  /// cantidad o un número de cuentas menor o igual que cero, y con
  /// [storageErrorCode] si no se pudo guardar.
  Future<RewardCode> create(RewardSpec spec);

  /// Los códigos generados, en el orden en que se crearon.
  Future<List<RewardCode>> list();
}
