import 'package:game_engine/game_engine.dart';

/// Datos de una carta que el motor no usa y que edita el profesor (CU-02):
/// descripción, traducción al español de la habilidad y audio.
class CardMeta {
  /// Crea los datos; lo que no se dio queda vacío.
  const CardMeta({
    this.description = '',
    this.translation = '',
    this.audio = '',
  });

  /// Descripción de la carta, en inglés.
  final String description;

  /// Traducción al español de la habilidad (ventana emergente del alumno).
  final String translation;

  /// Audio de pronunciación: ruta de un asset o dirección web.
  final String audio;

  /// Copia con algunos datos cambiados.
  CardMeta copyWith({
    String? description,
    String? translation,
    String? audio,
  }) => CardMeta(
    description: description ?? this.description,
    translation: translation ?? this.translation,
    audio: audio ?? this.audio,
  );
}

/// Carta del catálogo junto con su imagen.
class CatalogEntry {
  /// Crea una entrada con la [card] y la ruta de su [imageAsset]. Por
  /// defecto la carta está [active].
  const CatalogEntry({
    required this.card,
    required this.imageAsset,
    this.active = true,
    this.meta = const CardMeta(),
    this.custom = false,
  });

  /// Carta tal como la entiende el motor del juego.
  final GameCard card;

  /// Ruta de la imagen de la carta dentro de los assets de la app.
  final String imageAsset;

  /// Si la carta está activa: solo las activas salen en los sobres (RF-12) y
  /// entran en un mazo. El profesor puede desactivarla desde el panel (CU-02).
  final bool active;

  /// Descripción, traducción y audio de la carta.
  final CardMeta meta;

  /// Si la creó el profesor en el panel, en vez de venir de `cards.json`.
  final bool custom;

  /// Copia de la entrada con algunos datos cambiados.
  CatalogEntry copyWith({
    GameCard? card,
    String? imageAsset,
    bool? active,
    CardMeta? meta,
  }) => CatalogEntry(
    card: card ?? this.card,
    imageAsset: imageAsset ?? this.imageAsset,
    active: active ?? this.active,
    meta: meta ?? this.meta,
    custom: custom,
  );
}

/// Catálogo de cartas disponible en la app (RF-02).
///
/// Es de solo lectura: el profesor lo modifica desde el panel de
/// administración, no desde la app del estudiante.
class CardCatalog {
  /// Crea el catálogo con sus [entries].
  ///
  /// Lanza un [ArgumentError] si dos cartas tienen el mismo id.
  CardCatalog(List<CatalogEntry> entries)
    : entries = List.unmodifiable(entries),
      _byId = {for (final entry in entries) entry.card.id: entry} {
    if (_byId.length != entries.length) {
      throw ArgumentError('The catalog has repeated card ids');
    }
  }

  /// Todas las cartas, en el orden del catálogo.
  final List<CatalogEntry> entries;

  final Map<String, CatalogEntry> _byId;

  /// Las cartas, sin sus imágenes.
  List<GameCard> get cards => [for (final entry in entries) entry.card];

  /// Las cartas activas, sin sus imágenes (RF-12).
  List<GameCard> get activeCards => [
    for (final entry in entries)
      if (entry.active) entry.card,
  ];

  /// Los ids de las cartas desactivadas por el profesor.
  Set<String> get inactiveIds => {
    for (final entry in entries)
      if (!entry.active) entry.card.id,
  };

  /// Las cartas de tipo [T], por ejemplo `cardsOf<Creature>()`.
  List<T> cardsOf<T extends GameCard>() => cards.whereType<T>().toList();

  /// La entrada de la carta con este [id], o `null` si no existe.
  CatalogEntry? byId(String id) => _byId[id];

  /// Ruta de la imagen de [card].
  ///
  /// Lanza un [ArgumentError] si la carta no es del catálogo.
  String imageOf(GameCard card) {
    final entry = _byId[card.id];
    if (entry == null) {
      throw ArgumentError.value(card.id, 'card', 'Not in the catalog');
    }
    return entry.imageAsset;
  }
}
