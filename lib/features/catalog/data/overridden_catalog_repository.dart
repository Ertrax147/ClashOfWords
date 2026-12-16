import '../domain/card_catalog.dart';
import '../domain/catalog_admin_repository.dart';
import '../domain/catalog_repository.dart';

/// Catálogo base con los cambios del profesor aplicados encima (CU-02).
class OverriddenCatalogRepository implements CatalogRepository {
  /// Crea el repositorio sobre [base] con los cambios de [admin].
  const OverriddenCatalogRepository({required this.base, required this.admin});

  /// Catálogo original, el de `cards.json`.
  final CatalogRepository base;

  /// De dónde salen los cambios del profesor.
  final CatalogAdminRepository admin;

  @override
  Future<CardCatalog> loadCatalog() async {
    final catalog = await base.loadCatalog();
    final overrides = await admin.overrides();
    if (overrides.isEmpty) return catalog;
    return CardCatalog([
      for (final entry in catalog.entries)
        switch (overrides[entry.card.id]?.active) {
          final active? => entry.copyWith(active: active),
          null => entry,
        },
    ]);
  }
}
