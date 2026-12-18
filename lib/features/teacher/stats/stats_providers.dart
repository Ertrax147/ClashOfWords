import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../history/data/local_match_history_repository.dart';
import '../../history/domain/match_record.dart';
import '../courses/roster_providers.dart';
import 'data/local_stats_repository.dart';
import 'domain/stats_repository.dart';

/// Estadísticas del panel del profesor. Los tests pueden reemplazarlo; con
/// Supabase vendrán del servidor.
final statsRepositoryProvider = Provider<StatsRepository>(
  (ref) => LocalStatsRepository(
    roster: ref.watch(rosterRepositoryProvider),
    historyFor: (username) => LocalMatchHistoryRepository(username: username),
  ),
);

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
