import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_providers.dart';
import '../auth/domain/app_user.dart';
import 'data/shared_prefs_profile_repository.dart';
import 'domain/player_profile.dart';
import 'domain/profile_repository.dart';

/// Repositorio de perfil del estudiante con la sesión activa. Los tests
/// pueden reemplazarlo.
final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  final user = ref.watch(sessionProvider).value;
  final username = switch (user) {
    Student(:final username) => username,
    _ => '',
  };
  return SharedPrefsProfileRepository(username: username);
});

/// Perfil del estudiante, para mostrarlo en la interfaz (RF-12).
final profileProvider = StreamProvider.autoDispose<PlayerProfile>(
  (ref) => ref.watch(profileRepositoryProvider).watch(),
);
