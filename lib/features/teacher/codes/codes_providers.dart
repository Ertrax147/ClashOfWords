import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/local_reward_code_repository.dart';
import 'domain/reward_code.dart';
import 'domain/reward_code_repository.dart';

/// Códigos de recompensa del profesor (RF-07, CU-15).
///
/// Los tests pueden reemplazarlo. Mientras no exista Supabase, la versión
/// local guarda los códigos en `SharedPreferences`.
final rewardCodeRepositoryProvider = Provider<RewardCodeRepository>(
  (ref) => LocalRewardCodeRepository(),
);

/// Códigos generados, en el orden en que se crearon.
final rewardCodesProvider = FutureProvider.autoDispose<List<RewardCode>>(
  (ref) => ref.watch(rewardCodeRepositoryProvider).list(),
);

/// Texto por defecto para un error que no viene del contrato.
const rewardCodeUnexpectedError = 'Something went wrong. Please try again.';

/// Explica en inglés, para la pantalla, qué salió mal al generar un código.
String explainRewardCodeError(String code) => switch (code) {
  validationErrorCode => 'Check the reward data and try again.',
  storageErrorCode => 'Could not save the code. Please try again.',
  _ => rewardCodeUnexpectedError,
};
