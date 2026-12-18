import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_providers.dart';
import '../auth/domain/app_user.dart';
import '../catalog/catalog_providers.dart';
import '../deck_builder/deck_providers.dart';
import '../deck_builder/domain/saved_deck.dart';
import '../profile/profile_providers.dart';
import 'data/local_collection_repository.dart';
import 'data/supabase_collection_repository.dart';
import 'domain/collection.dart';
import 'domain/collection_repository.dart';
import 'domain/grant_starter_deck.dart';

/// Repositorio de la colección del estudiante con la sesión activa. Los
/// tests pueden reemplazarlo.
final collectionRepositoryProvider = FutureProvider<CollectionRepository>((
  ref,
) async {
  final catalog = await ref.watch(catalogProvider.future);
  final user = ref.watch(sessionProvider).value;
  final username = switch (user) {
    Student(:final username) => username,
    _ => '',
  };
  final local = LocalCollectionRepository(username: username, catalog: catalog);
  return SupabaseCollectionRepository(localFallback: local);
});

/// Colección del estudiante, para mostrarla en la interfaz (CU-10).
final collectionProvider = FutureProvider.autoDispose<Collection>((ref) async {
  final repository = await ref.watch(collectionRepositoryProvider.future);
  return repository.load();
});

/// Entrega el mazo inicial la primera vez que el estudiante entra (RF-11).
/// Se vuelve a leer con `ref.invalidate` después de entregarlo, para que la
/// colección, los mazos y el perfil se actualicen.
///
/// Vale el mazo entregado solo la primera vez, y `null` las demás.
final starterDeckGrantProvider = FutureProvider.autoDispose<SavedDeck?>((
  ref,
) async {
  // Sin un estudiante con sesión (por ejemplo, justo al cerrarla) no hay a
  // quién entregarle el mazo: así no se crea un perfil "fantasma".
  final user = ref.watch(sessionProvider).value;
  if (user is! Student) return null;
  final collection = await ref.watch(collectionRepositoryProvider.future);
  final granted = await grantStarterDeckOnce(
    profiles: ref.watch(profileRepositoryProvider),
    collection: collection,
    decks: ref.watch(deckRepositoryProvider),
  );
  ref.invalidate(collectionProvider);
  ref.invalidate(savedDecksProvider);
  ref.invalidate(activeDeckIdProvider);
  ref.invalidate(profileProvider);
  return granted;
});
