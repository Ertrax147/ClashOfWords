import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import '../../core/connectivity/connectivity_service.dart';
import '../../core/supabase/supabase_config.dart';
import '../auth/auth_providers.dart';
import '../auth/domain/app_user.dart';
import 'data/shared_prefs_deck_repository.dart';
import 'data/supabase_deck_repository.dart';
import 'domain/deck_repository.dart';
import 'domain/saved_deck.dart';

/// Repositorio de mazos que usa la app (API-12, API-13).
/// Usa Supabase solo para un estudiante con sesión de Supabase; en modo
/// local, sin conexión o en tests, usa [SharedPrefsDeckRepository], con los
/// mazos de cada usuario por separado.
final deckRepositoryProvider = Provider<DeckRepository>((ref) {
  final user = ref.watch(sessionProvider).value;
  final username = switch (user) {
    Student(:final username) => username,
    _ => '',
  };
  final local = SharedPrefsDeckRepository(username: username);
  if (user is Student &&
      SupabaseConfig.isConfigured &&
      SupabaseConfig.isInitialized &&
      Supabase.instance.client.auth.currentSession != null) {
    return SupabaseDeckRepository(
      localFallback: local,
      connectivity: ref.watch(connectivityServiceProvider),
    );
  }
  return local;
});

/// Id del mazo activo (el que se usa para jugar), o `null` si no hay. Se
/// vuelve a leer con `ref.invalidate` al cambiarlo.
final activeDeckIdProvider = FutureProvider.autoDispose<String?>(
  (ref) => ref.watch(deckRepositoryProvider).loadActiveId(),
);

/// Mazos guardados. Se vuelve a leer con `ref.invalidate` después de guardar
/// o borrar uno.
final savedDecksProvider = FutureProvider.autoDispose<List<SavedDeck>>(
  (ref) => ref.watch(deckRepositoryProvider).loadAll(),
);
