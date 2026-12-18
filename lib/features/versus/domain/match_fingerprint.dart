import 'package:game_engine/game_engine.dart';

/// Resumen del estado visible de [match], para comprobar que las dos
/// tablets tienen la misma partida (RF-17).
///
/// Cubre la fase, el orden de cada pila, la Creature en la mesa con sus
/// Items, los Effects en juego con lo que les queda, los valores de la
/// Creature y si cada uno ya usó su activa. Si el host y el cliente aplican
/// las mismas jugadas desde la misma semilla, el resumen coincide; si no,
/// se desincronizaron.
int matchFingerprint(GameMatch match) {
  final buffer = StringBuffer(match.phase.name);
  String ids(Iterable<MatchCard> cards) => cards.map((c) => c.id).join(',');
  String duration(ClashDuration? value) => switch (value) {
    null => '-',
    ClashDuration(isInfinite: true) => 'inf',
    ClashDuration(:final clashes) => '$clashes',
  };
  for (final player in Player.values) {
    final area = match.area(player);
    buffer
      ..write('|${player.name}')
      ..write('|d:${ids(area.deck)}')
      ..write('|h:${ids(area.hand)}')
      ..write('|x:${ids(area.discardStack)}')
      ..write('|t:${ids(area.trophyStack)}')
      ..write('|z:${ids(area.tiedCards)}')
      ..write('|u:${match.hasUsedActive(player)}');
    if (area.creatureInPlay case final inPlay?) {
      buffer.write(
        '|c:${inPlay.creature.id}/${ids(inPlay.items)}'
        '/${duration(inPlay.remaining)}',
      );
      if (match.statsOf(player) case final stats?) {
        buffer.write('/${stats.power}/${stats.rarity.name}');
      }
    }
    for (final effect in area.effectsInPlay) {
      buffer.write('|e:${effect.effect.id}/${duration(effect.remaining)}');
    }
  }
  return fnv1a(buffer.toString());
}

/// Hash FNV-1a de 32 bits de [text]. Se usa en vez de `String.hashCode`
/// porque su valor no está garantizado entre ejecuciones.
int fnv1a(String text) {
  var hash = 0x811c9dc5;
  for (final unit in text.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash;
}
