/// Cambio local que el profesor hizo sobre una carta del catálogo (CU-02).
///
/// Solo trae lo que el profesor tocó: lo que viene `null` se queda como está
/// en `cards.json`.
class CardOverride {
  /// Crea el cambio. [active] en `false` desactiva la carta.
  const CardOverride({this.active});

  /// Si la carta está activa, o `null` para dejar la del catálogo base.
  final bool? active;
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
}
