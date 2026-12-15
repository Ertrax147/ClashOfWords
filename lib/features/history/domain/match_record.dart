import 'dart:math';

/// Modalidad de una partida jugada (RF-09).
enum MatchMode {
  /// Contra el sistema, en nivel Fácil o Normal (RF-15).
  vsSystem,

  /// 1 vs 1 entre dos tablets cercanas (RF-16).
  localOneVsOne,
}

/// Nivel del rival en una partida contra el sistema (RF-15).
enum MatchDifficulty {
  /// Fácil: el rival juega con un mazo al azar.
  easy,

  /// Normal: Items y Effects acordes a las Class de sus Creatures.
  normal,
}

/// Cómo le fue al estudiante en la partida.
enum MatchOutcome {
  /// Terminó con más trofeos que el rival.
  win,

  /// Terminó con menos trofeos que el rival.
  loss,

  /// Los dos terminaron con la misma cantidad de trofeos.
  draw,
}

/// Una partida terminada del estudiante, para su historial (RF-09, CU-13).
class MatchRecord {
  /// Crea el registro.
  const MatchRecord({
    required this.id,
    required this.mode,
    required this.outcome,
    required this.myTrophies,
    required this.opponentTrophies,
    required this.playedAt,
    this.difficulty,
    this.synced = false,
  });

  /// Identificador único, generado en la tablet. Evita registrar dos veces
  /// la misma partida cuando se sincronice.
  final String id;

  /// Modalidad de la partida.
  final MatchMode mode;

  /// Nivel del rival, o `null` si no fue contra el sistema.
  final MatchDifficulty? difficulty;

  /// Resultado para el estudiante.
  final MatchOutcome outcome;

  /// Trofeos con los que terminó el estudiante.
  final int myTrophies;

  /// Trofeos con los que terminó el rival.
  final int opponentTrophies;

  /// Cuándo terminó la partida.
  final DateTime playedAt;

  /// Si ya se envió a la nube. Las partidas guardadas solo en la tablet se
  /// marcan como "not synced yet" (CU-13, flujo 2b).
  final bool synced;

  /// Genera un UUID versión 4 para una partida nueva.
  static String newId([Random? random]) {
    final rng = random ?? Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = [
      for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0'),
    ].join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }
}
