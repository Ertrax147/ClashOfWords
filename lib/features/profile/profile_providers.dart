import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import '../../core/supabase/supabase_config.dart';
import '../auth/auth_providers.dart';
import '../auth/domain/app_user.dart';
import 'data/shared_prefs_profile_repository.dart';
import 'data/supabase_profile_repository.dart';
import 'domain/player_profile.dart';
import 'domain/profile_repository.dart';

/// Repositorio de perfil del estudiante con la sesión activa. Con sesión de
/// Supabase, el saldo de coins se lee de la nube. Los tests pueden
/// reemplazarlo.
final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  final user = ref.watch(sessionProvider).value;
  final username = switch (user) {
    Student(:final username) => username,
    _ => '',
  };
  final local = SharedPrefsProfileRepository(username: username);
  if (user is Student &&
      SupabaseConfig.isConfigured &&
      SupabaseConfig.isInitialized &&
      Supabase.instance.client.auth.currentSession != null) {
    return SupabaseProfileRepository(local: local);
  }
  return local;
});

/// Perfil del estudiante, para mostrarlo en la interfaz (RF-12).
final profileProvider = StreamProvider.autoDispose<PlayerProfile>(
  (ref) => ref.watch(profileRepositoryProvider).watch(),
);
