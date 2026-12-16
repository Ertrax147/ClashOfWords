/// Cambio local que el profesor hizo sobre una carta del catálogo (CU-02).
///
/// Solo trae lo que el profesor tocó: lo que viene `null` se queda como está
/// en `cards.json`.
class CardOverride {
  /// Crea el cambio. [active] en `false` desactiva la carta.
  const CardOverride({
    this.active,
    this.name,
    this.description,
    this.translation,
    this.image,
    this.audio,
  });

  /// Si la carta está activa, o `null` para dejar la del catálogo base.
  final bool? active;

  /// Nombre nuevo.
  final String? name;

  /// Descripción nueva.
  final String? description;

  /// Traducción al español de la habilidad.
  final String? translation;

  /// Imagen nueva: ruta de un asset.
  final String? image;

  /// Audio nuevo: ruta de un asset o dirección web.
  final String? audio;

  /// Este cambio con lo que [other] sí trae encima.
  CardOverride merge(CardOverride other) => CardOverride(
    active: other.active ?? active,
    name: other.name ?? name,
    description: other.description ?? description,
    translation: other.translation ?? translation,
    image: other.image ?? image,
    audio: other.audio ?? audio,
  );
}

/// Administración del catálogo por el profesor (CU-02, RF-02).
///
/// Hoy los cambios se guardan en la tablet como overrides sobre
/// `cards.json`; cuando exista Supabase esto pasará por la API del catálogo y
/// la nube mandará.
abstract interface class CatalogAdminRepository {
  /// Los cambios guardados, por id de carta.
  Future<Map<String, CardOverride>> overrides();

  /// Activa o desactiva la carta [cardId]. Una carta desactivada no sale en
  /// los sobres y un mazo que la tenga deja de ser válido.
  Future<void> setActive(String cardId, {required bool active});

  /// Guarda los datos de [change] que no son `null` para la carta [cardId],
  /// sin tocar los demás.
  Future<void> saveOverride(String cardId, CardOverride change);

  /// Las cartas que creó el profesor, en el mismo formato de `cards.json`.
  Future<List<Map<String, dynamic>>> customCards();

  /// Agrega una carta creada por el profesor, en el formato de `cards.json`.
  Future<void> addCustomCard(Map<String, dynamic> card);
}
