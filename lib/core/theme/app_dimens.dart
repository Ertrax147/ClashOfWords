/// Radios de esquina comunes. Lo de adentro de un panel usa un radio menor
/// que el panel, para que las esquinas se vean paralelas.
abstract final class AppRadius {
  /// Campos de texto, botones rectangulares y elementos dentro de un panel.
  static const double control = 12;

  /// Paneles, tarjetas y ventanas.
  static const double card = 16;

  /// Botones con degradado, píldoras y chips.
  static const double pill = 28;
}

/// Escala de espacios, múltiplos de 4 dp.
abstract final class AppSpacing {
  /// Unidad base.
  static const double unit = 4;

  /// 4 dp.
  static const double xs = unit;

  /// 8 dp.
  static const double sm = 2 * unit;

  /// 12 dp.
  static const double md = 3 * unit;

  /// 16 dp.
  static const double lg = 4 * unit;

  /// 24 dp.
  static const double xl = 6 * unit;

  /// 32 dp.
  static const double xxl = 8 * unit;
}
