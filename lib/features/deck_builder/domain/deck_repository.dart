import 'saved_deck.dart';

/// Códigos de error de validación y persistencia de mazos (RF-03, API-13).
const deckRuleViolationCode = 'DECK_RULE_VIOLATION';
const deckSizeRuleCode = 'DECK_SIZE';
const maxCopiesRuleCode = 'MAX_COPIES';
const initialEffectCountRuleCode = 'INITIAL_EFFECT_COUNT';
const cardNotOwnedRuleCode = 'CARD_NOT_OWNED';
const cardInactiveRuleCode = 'CARD_INACTIVE';

/// Error al guardar o consultar mazos en el servidor (API-12, API-13).
///
/// Cuando el servidor rechaza el mazo por HTTP 422 (`DECK_RULE_VIOLATION`),
/// [code] contiene la regla específica que falló (`DECK_SIZE`, `MAX_COPIES`,
/// `INITIAL_EFFECT_COUNT`, `CARD_NOT_OWNED` o `CARD_INACTIVE`).
class DeckException implements Exception {
  /// Crea la excepción con su [code] estable y [message] opcional.
  const DeckException(this.code, [this.message]);

  /// Código de regla o error devuelto por el servidor.
  final String code;

  /// Mensaje descriptivo opcional.
  final String? message;

  @override
  String toString() => message == null ? code : '$code: $message';
}

/// Dónde se guardan los mazos del estudiante (RF-03).
abstract interface class DeckRepository {
  /// Todos los mazos guardados, del más antiguo al más nuevo.
  Future<List<SavedDeck>> loadAll();

  /// Guarda [deck]; si ya había un mazo con ese id, lo reemplaza.
  Future<void> save(SavedDeck deck);

  /// Borra el mazo con este [id], si existe. Si era el mazo activo, deja de
  /// serlo.
  Future<void> delete(String id);

  /// Id del mazo activo, el que se usa para jugar, o `null` si no hay.
  Future<String?> loadActiveId();

  /// Marca como activo el mazo con este [id], o deja sin mazo activo con
  /// `null`.
  Future<void> saveActiveId(String? id);
}
