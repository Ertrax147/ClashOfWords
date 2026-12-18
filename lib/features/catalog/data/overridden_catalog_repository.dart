import '../domain/card_catalog.dart';
import '../domain/card_rename.dart';
import '../domain/catalog_admin_repository.dart';
import '../domain/catalog_repository.dart';
import 'asset_catalog_repository.dart';
import 'models/card_model.dart';

/// Catálogo base más las cartas del profesor, con sus cambios encima (CU-02).
class OverriddenCatalogRepository implements CatalogRepository {
  /// Crea el repositorio sobre [base] con lo que guarda [admin].
  const OverriddenCatalogRepository({required this.base, required this.admin});

  /// Catálogo original, el de `cards.json`.
  final CatalogRepository base;

  /// De dónde salen las cartas y los cambios del profesor.
  final CatalogAdminRepository admin;

  @override
  Future<CardCatalog> loadCatalog() async {
    final catalog = await base.loadCatalog();
    final overrides = await admin.overrides();
    final custom = await admin.customCards();
    if (overrides.isEmpty && custom.isEmpty) return catalog;

    final entries = [
      ...catalog.entries,
      for (final json in custom) ?_customEntry(json),
    ];
    return CardCatalog([
      for (final entry in entries) _apply(entry, overrides[entry.card.id]),
    ]);
  }

  CatalogEntry? _customEntry(Map<String, dynamic> json) {
    try {
      final entry = CardModel.fromJson(
        json,
      ).toEntry(AssetCatalogRepository.imageFolder);
      return CatalogEntry(
        card: entry.card,
        imageAsset: (json['image'] as String?) ?? cardBackPlaceholder,
        active: entry.active,
        custom: true,
      );
    } on Object {
      // Una carta guardada que ya no se entiende se omite, no rompe el catálogo.
      return null;
    }
  }

  CatalogEntry _apply(CatalogEntry entry, CardOverride? change) {
    if (change == null) return entry;
    return entry.copyWith(
      card: change.name == null ? null : renamedCard(entry.card, change.name!),
      imageAsset: change.image,
      active: change.active,
      meta: entry.meta.copyWith(
        description: change.description,
        translation: change.translation,
        audio: change.audio,
      ),
    );
  }

  /// Imagen de las cartas creadas sin imagen propia.
  static const cardBackPlaceholder = 'assets/cards/card-back.jpg';
}
