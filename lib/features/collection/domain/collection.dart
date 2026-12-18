/// De dónde salieron las cartas que el estudiante tiene (CU-10).
enum CardOrigin {
  /// Entregadas con el mazo inicial (RF-11).
  starterDeck,

  /// Compradas en un sobre.
  pack,

  /// Recibidas en un intercambio 1 vs 1.
  trade,
}

/// Cartas que tiene el estudiante, con cuántas copias de cada una y de
/// dónde salieron (CU-10). No es un mazo: es todo lo que puede usar para
/// armar uno (RF-03).
class Collection {
  /// Crea la colección. [copies] va por id de carta y, dentro, por
  /// [CardOrigin].
  const Collection({this.copies = const {}});

  /// Copias de cada carta, por id de carta y origen.
  final Map<String, Map<CardOrigin, int>> copies;

  /// Copias que hay de la carta [cardId], sumando todos los orígenes.
  int copiesOf(String cardId) {
    final perOrigin = copies[cardId];
    if (perOrigin == null) return 0;
    return perOrigin.values.fold(0, (sum, count) => sum + count);
  }

  /// Copia la colección sumando una unidad de cada id en [cardIds], con el
  /// [origin] indicado.
  Collection withAdded(List<String> cardIds, CardOrigin origin) {
    final updated = <String, Map<CardOrigin, int>>{
      for (final entry in copies.entries) entry.key: Map.of(entry.value),
    };
    for (final cardId in cardIds) {
      final perOrigin = updated.putIfAbsent(cardId, () => {});
      perOrigin[origin] = (perOrigin[origin] ?? 0) + 1;
    }
    return Collection(copies: updated);
  }

  /// Copia la colección quitando una unidad de cada id en [cardIds], por
  /// ejemplo la carta que el estudiante entregó en un intercambio (RF-13).
  ///
  /// Se descuenta primero de las copias recibidas en intercambios, luego de
  /// las de sobres y al final de las del mazo inicial. Un id que no está en
  /// la colección se ignora.
  Collection withRemoved(List<String> cardIds) {
    final updated = <String, Map<CardOrigin, int>>{
      for (final entry in copies.entries) entry.key: Map.of(entry.value),
    };
    for (final cardId in cardIds) {
      final perOrigin = updated[cardId];
      if (perOrigin == null) continue;
      for (final origin in CardOrigin.values.reversed) {
        final count = perOrigin[origin] ?? 0;
        if (count <= 0) continue;
        if (count == 1) {
          perOrigin.remove(origin);
        } else {
          perOrigin[origin] = count - 1;
        }
        break;
      }
      if (perOrigin.values.every((count) => count <= 0)) {
        updated.remove(cardId);
      }
    }
    return Collection(copies: updated);
  }
}
