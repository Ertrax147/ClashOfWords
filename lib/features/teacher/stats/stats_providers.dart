import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_config.dart';
import '../../history/data/local_match_history_repository.dart';
import '../../history/domain/match_record.dart';
import '../courses/roster_providers.dart';
import 'data/local_stats_repository.dart';
import 'data/supabase_stats_repository.dart';
import 'domain/stats_repository.dart';

/// Estadísticas del panel del profesor. Los tests pueden reemplazarlo; con
/// Supabase vendrán del servidor.
final statsRepositoryProvider = Provider<StatsRepository>((ref) {
  final local = LocalStatsRepository(
    roster: ref.watch(rosterRepositoryProvider),
    historyFor: (username) => LocalMatchHistoryRepository(username: username),
  );
  // Con Supabase, las estadísticas cubren las partidas de todas las tablets
  // (API-27, API-28); sin servidor se calculan con el historial local.
  if (SupabaseConfig.isConfigured && SupabaseConfig.isInitialized) {
    return SupabaseStatsRepository(localFallback: local);
  }
  return local;
});

/// Estadísticas de un curso.
final courseStatsProvider = FutureProvider.autoDispose
    .family<CourseStats, String>(
      (ref, courseId) => ref.watch(statsRepositoryProvider).forCourse(courseId),
    );

/// Partidas recientes de un estudiante.
final recentMatchesProvider = FutureProvider.autoDispose
    .family<List<MatchRecord>, String>(
      (ref, username) =>
          ref.watch(statsRepositoryProvider).recentMatches(username),
    );
