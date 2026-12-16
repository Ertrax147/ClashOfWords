import 'package:flutter/material.dart';

/// Duraciones y curvas de las animaciones cortas de la interfaz.
///
/// Usan los tokens de movimiento de Material 3. Todas quedan entre 150 y
/// 400 ms y ninguna bloquea: el estudiante puede tocar mientras se mueven.
abstract final class AppMotion {
  /// Respuesta a un toque o a pasar el mouse (200 ms).
  static const Duration quick = Durations.short4;

  /// Cambio de contenido dentro de una tarjeta o ventana (250 ms).
  static const Duration standard = Durations.medium1;

  /// Entrada de ventanas y elementos del menú (300 ms).
  static const Duration enter = Durations.medium2;

  /// Salida de una ventana (150 ms).
  static const Duration exit = Durations.short3;

  /// Curva de los cambios de estado.
  static const Curve curve = Easing.standard;

  /// Curva de lo que aparece.
  static const Curve enterCurve = Easing.emphasizedDecelerate;

  /// Curva de lo que desaparece.
  static const Curve exitCurve = Easing.emphasizedAccelerate;

  /// Si el sistema pidió quitar las animaciones.
  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);

  /// [duration], o cero si el sistema pidió quitar las animaciones.
  static Duration of(BuildContext context, Duration duration) =>
      reduced(context) ? Duration.zero : duration;
}
