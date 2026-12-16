import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/asset_catalog_repository.dart';
import 'data/local_catalog_admin_repository.dart';
import 'data/overridden_catalog_repository.dart';
import 'domain/card_catalog.dart';
import 'domain/catalog_admin_repository.dart';
import 'domain/catalog_repository.dart';

/// Cambios del profesor sobre el catálogo (CU-02). Los tests pueden
/// reemplazarlo.
final catalogAdminRepositoryProvider = Provider<CatalogAdminRepository>(
  (ref) => const LocalCatalogAdminRepository(),
);

/// Repositorio del catálogo que usa la app: las cartas de `cards.json` con
/// los cambios del profesor encima. Los tests pueden reemplazarlo.
final catalogRepositoryProvider = Provider<CatalogRepository>(
  (ref) => OverriddenCatalogRepository(
    base: AssetCatalogRepository(),
    admin: ref.watch(catalogAdminRepositoryProvider),
  ),
);

/// Catálogo de cartas, cargado una vez y compartido por toda la app. Se
/// vuelve a leer con `ref.invalidate` cuando el profesor cambia una carta.
final catalogProvider = FutureProvider<CardCatalog>(
  (ref) => ref.watch(catalogRepositoryProvider).loadCatalog(),
);
