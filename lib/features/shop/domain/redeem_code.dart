/// Código de canje que entrega el profesor (RF-07).
class RedeemCode {
  /// Crea el código [code] con su recompensa.
  const RedeemCode({
    required this.code,
    this.coins = 0,
    this.packs = 0,
    this.maxRedemptions,
  });

  /// Texto del código, en mayúsculas y sin espacios.
  final String code;

  /// Coins que otorga.
  final int coins;

  /// Sobres de 3 cartas que otorga, sin descontar coins (CU-12).
  final int packs;

  /// Cuántas veces se puede canjear en total, o `null` si no tiene límite.
  final int? maxRedemptions;
}

/// De dónde salen los códigos de canje que la tablet conoce.
///
/// Hoy son los guardados en la tablet; la etapa 7b los creará desde el
/// panel del profesor y más adelante vendrán del servidor.
abstract interface class RedeemCodeSource {
  /// El código [code], ya normalizado, o `null` si no existe.
  Future<RedeemCode?> find(String code);
}

/// Sin códigos: nada se puede canjear.
class EmptyRedeemCodeSource implements RedeemCodeSource {
  /// Crea la fuente vacía.
  const EmptyRedeemCodeSource();

  @override
  Future<RedeemCode?> find(String code) async => null;
}

/// Códigos de prueba para depurar, mientras no exista el panel del
/// profesor. No se usan en el build release.
class DebugRedeemCodeSource implements RedeemCodeSource {
  /// Crea la fuente de prueba.
  const DebugRedeemCodeSource();

  /// Códigos disponibles.
  static const codes = [
    RedeemCode(code: 'COINS50', coins: 50),
    RedeemCode(code: 'PACK1', packs: 1),
    RedeemCode(code: 'ONCE', coins: 20, maxRedemptions: 1),
  ];

  @override
  Future<RedeemCode?> find(String code) async {
    for (final candidate in codes) {
      if (candidate.code == code) return candidate;
    }
    return null;
  }
}

/// Busca el código en varias fuentes, en orden: la primera que lo conoce
/// gana (por ejemplo, los códigos del profesor y luego los de prueba).
class CompositeRedeemCodeSource implements RedeemCodeSource {
  /// Crea la fuente con las [sources] a consultar.
  const CompositeRedeemCodeSource(this.sources);

  /// Fuentes, de la más a la menos prioritaria.
  final List<RedeemCodeSource> sources;

  @override
  Future<RedeemCode?> find(String code) async {
    for (final source in sources) {
      final found = await source.find(code);
      if (found != null) return found;
    }
    return null;
  }
}
