import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase/supabase_config.dart';
import 'data/asset_catalog_repository.dart';
import 'data/local_catalog_admin_repository.dart';
import 'data/overridden_catalog_repository.dart';
import 'data/supabase_catalog_admin_repository.dart';
import 'data/supabase_catalog_repository.dart';
import 'domain/card_catalog.dart';
import 'domain/catalog_admin_repository.dart';
import 'domain/catalog_repository.dart';

/// Cambios del profesor sobre el catálogo (CU-02). Si Supabase está
/// configurado e inicializado, guarda los cambios en la nube (API-07,
/// API-08, API-09); de lo contrario usa almacenamiento local.
final catalogAdminRepositoryProvider = Provider<CatalogAdminRepository>((ref) {
  if (SupabaseConfig.isConfigured && SupabaseConfig.isInitialized) {
    return SupabaseCatalogAdminRepository(client: Supabase.instance.client);
  }
  return const LocalCatalogAdminRepository();
});

/// Repositorio del catálogo que usa la app: si Supabase está configurado e
/// inicializado sincroniza los cambios desde la nube (API-04) sobre
/// `cards.json`; de lo contrario usa solo las cartas locales con los
/// overrides del profesor.
final catalogRepositoryProvider = Provider<CatalogRepository>((ref) {
  final base = OverriddenCatalogRepository(
    base: AssetCatalogRepository(),
    admin: ref.watch(catalogAdminRepositoryProvider),
  );
  if (SupabaseConfig.isConfigured && SupabaseConfig.isInitialized) {
    return SupabaseCatalogRepository(
      client: Supabase.instance.client,
      base: base,
    );
  }
  return base;
});

/// Catálogo de cartas, cargado una vez y compartido por toda la app. Se
/// vuelve a leer con `ref.invalidate` cuando el profesor cambia una carta.
final catalogProvider = FutureProvider<CardCatalog>(
  (ref) => ref.watch(catalogRepositoryProvider).loadCatalog(),
);
