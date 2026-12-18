import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/supabase/supabase_config.dart';
import '../auth/auth_providers.dart';
import '../auth/domain/app_user.dart';
import 'data/local_card_acquisition_repository.dart';
import 'data/local_match_history_repository.dart';
import 'data/supabase_match_history_repository.dart';
import 'domain/card_acquisition_record.dart';
import 'domain/match_history_repository.dart';
import 'domain/match_record.dart';

/// Historial de partidas del estudiante con la sesión activa, o `null` si
/// no hay un estudiante con sesión (por ejemplo, el profesor). Los tests
/// pueden reemplazarlo.
final matchHistoryRepositoryProvider = Provider<MatchHistoryRepository?>((ref) {
  final user = ref.watch(sessionProvider).value;
  return switch (user) {
    Student(:final username) =>
      SupabaseConfig.isConfigured && SupabaseConfig.isInitialized
          // Con Supabase, las partidas se envían a la nube (API-18) y el
          // historial junta las de la nube (API-19) con las pendientes.
          ? SupabaseMatchHistoryRepository(
              local: LocalMatchHistoryRepository(username: username),
            )
          : LocalMatchHistoryRepository(username: username),
    _ => null,
  };
});

/// Partidas del estudiante, de la más reciente a la más antigua (CU-13).
final matchHistoryProvider = FutureProvider.autoDispose<List<MatchRecord>>(
  (ref) async =>
      await ref.watch(matchHistoryRepositoryProvider)?.loadMine() ?? const [],
);

/// Historial local de cartas obtenidas (packs y códigos) del estudiante actual.
final cardAcquisitionRepositoryProvider =
    Provider<LocalCardAcquisitionRepository?>((ref) {
  final user = ref.watch(sessionProvider).value;
  return switch (user) {
    Student(:final username) =>
      LocalCardAcquisitionRepository(username: username),
    _ => null,
  };
});

/// Cartas obtenidas en packs y códigos, de la más reciente a la más antigua.
final cardAcquisitionHistoryProvider =
    FutureProvider.autoDispose<List<CardAcquisitionRecord>>(
  (ref) async =>
      await ref.watch(cardAcquisitionRepositoryProvider)?.loadAll() ?? const [],
);
