import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_config.dart';
import 'data/local_reward_code_repository.dart';
import 'data/supabase_reward_code_repository.dart';
import 'domain/reward_code.dart';
import 'domain/reward_code_repository.dart';

/// Códigos de recompensa del profesor (RF-07, CU-15).
///
/// Usa `SupabaseRewardCodeRepository` cuando `SupabaseConfig.isConfigured`
/// es true, con respaldo automático en `LocalRewardCodeRepository`.
final rewardCodeRepositoryProvider = Provider<RewardCodeRepository>((ref) {
  final local = LocalRewardCodeRepository();
  if (SupabaseConfig.isConfigured) {
    return SupabaseRewardCodeRepository(localFallback: local);
  }
  return local;
});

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
