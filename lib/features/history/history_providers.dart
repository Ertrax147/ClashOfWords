import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_providers.dart';
import '../auth/domain/app_user.dart';
import 'data/local_match_history_repository.dart';
import 'domain/match_history_repository.dart';
import 'domain/match_record.dart';

/// Historial de partidas del estudiante con la sesión activa, o `null` si
/// no hay un estudiante con sesión (por ejemplo, el profesor). Los tests
/// pueden reemplazarlo.
final matchHistoryRepositoryProvider = Provider<MatchHistoryRepository?>((ref) {
  final user = ref.watch(sessionProvider).value;
  return switch (user) {
    Student(:final username) => LocalMatchHistoryRepository(username: username),
    _ => null,
  };
});

/// Partidas del estudiante, de la más reciente a la más antigua (CU-13).
final matchHistoryProvider = FutureProvider.autoDispose<List<MatchRecord>>(
  (ref) async =>
      await ref.watch(matchHistoryRepositoryProvider)?.loadMine() ?? const [],
);
