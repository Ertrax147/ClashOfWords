import 'package:flutter/material.dart';

/// Paleta común de la app, tomada del diseño de Figma del equipo: fondo
/// degradado morado oscuro, paneles #1E1B2E, acento morado y botones
/// amarillo-naranjo.
///
/// Los pares de texto y fondo cumplen contraste WCAG 2.1 AA (RNF-10): 4.5:1
/// para texto normal. Un test lo comprueba.
abstract final class AppColors {
  /// Arriba del fondo degradado.
  static const backgroundTop = Color(0xFF2A1B5E);

  /// Abajo del fondo degradado; también el color liso de respaldo.
  static const backgroundBottom = Color(0xFF120A26);

  /// Panel de ventanas y tarjetas.
  static const panel = Color(0xFF1E1B2E);

  /// Borde de los paneles.
  static const panelBorder = Color(0xFF3A2F5C);

  /// Acento morado.
  static const accent = Color(0xFF7C3AED);

  /// Magenta del final del degradado del botón secundario.
  static const magenta = Color(0xFFC026D3);

  /// Fondo de los campos de texto.
  static const input = Color(0xFF2A2640);

  /// Degradado del botón principal: amarillo a naranjo.
  static const primaryStart = Color(0xFFFBBF24);
  static const primaryEnd = Color(0xFFEA7C0C);

  /// Texto sobre el botón principal.
  static const onPrimary = Color(0xFF1A1033);

  /// Naranjo de "Clash of", de los títulos destacados y de las monedas.
  static const orange = Color(0xFFF59E0B);

  /// Amarillo del botón de regalo.
  static const gift = Color(0xFFFBBF24);

  /// Lavanda del texto secundario y del botón "Game Rules".
  static const lavender = Color(0xFFA59BC8);

  /// Texto principal.
  static const textPrimary = Color(0xFFFFFFFF);

  /// Verde de "PACK OPENED SUCCESSFULLY!" y otros éxitos.
  static const success = Color(0xFF34D399);

  /// Mensajes de error.
  static const error = Color(0xFFFF8A80);

  /// Texto sobre el botón lavanda.
  static const onLavender = Color(0xFF1A1033);
}
