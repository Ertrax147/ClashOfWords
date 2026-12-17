import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_dimens.dart';
import 'app_transitions.dart';

/// Alto mínimo de los controles táctiles, en dp (RNF-10).
const double minTouchTarget = 48;

/// Tamaño mínimo del texto, en pt (RNF-10).
const double minFontSize = 14;

/// Fuente redondeada de los títulos y botones (Fredoka, en `assets/fonts`).
const _heading = 'Fredoka';

/// Tema común de la app: fondo liso, texto de 14 pt o más, botones grandes
/// y transiciones simples (RNF-10).
ThemeData buildAppTheme() {
  const scheme = ColorScheme.dark(
    primary: AppColors.primaryEnd,
    onPrimary: AppColors.onPrimary,
    secondary: AppColors.accent,
    onSecondary: AppColors.textPrimary,
    surface: AppColors.panel,
    onSurface: AppColors.textPrimary,
    error: AppColors.error,
    onError: AppColors.onPrimary,
  );

  // Ningún estilo baja de 14 pt, ni siquiera los de apoyo (labelSmall, etc.).
  const textTheme = TextTheme(
    displayLarge: TextStyle(
      fontFamily: _heading,
      fontSize: 40,
      fontWeight: FontWeight.w700,
    ),
    displayMedium: TextStyle(
      fontFamily: _heading,
      fontSize: 34,
      fontWeight: FontWeight.w800,
    ),
    displaySmall: TextStyle(
      fontFamily: _heading,
      fontSize: 30,
      fontWeight: FontWeight.w800,
    ),
    headlineLarge: TextStyle(
      fontFamily: _heading,
      fontSize: 28,
      fontWeight: FontWeight.w700,
    ),
    headlineMedium: TextStyle(
      fontFamily: _heading,
      fontSize: 24,
      fontWeight: FontWeight.w700,
    ),
    headlineSmall: TextStyle(
      fontFamily: _heading,
      fontSize: 22,
      fontWeight: FontWeight.w700,
    ),
    titleLarge: TextStyle(
      fontFamily: _heading,
      fontSize: 20,
      fontWeight: FontWeight.w700,
    ),
    titleMedium: TextStyle(
      fontFamily: _heading,
      fontSize: 18,
      fontWeight: FontWeight.w600,
    ),
    titleSmall: TextStyle(
      fontFamily: _heading,
      fontSize: 16,
      fontWeight: FontWeight.w600,
    ),
    bodyLarge: TextStyle(fontSize: 18),
    bodyMedium: TextStyle(fontSize: 16),
    bodySmall: TextStyle(fontSize: minFontSize),
    labelLarge: TextStyle(
      fontFamily: _heading,
      fontSize: 18,
      fontWeight: FontWeight.w700,
    ),
    labelMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    labelSmall: TextStyle(fontSize: minFontSize, fontWeight: FontWeight.w600),
  );

  final bigButtonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(AppRadius.control),
  );
  const bigButtonSize = Size(minTouchTarget, 56);

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.backgroundBottom,
    // Ondas simples en vez del destello InkSparkle, que usa un shader.
    splashFactory: InkRipple.splashFactory,
    // Estados de mouse y teclado visibles sobre fondos oscuros.
    hoverColor: AppColors.textPrimary.withValues(alpha: 0.08),
    focusColor: AppColors.textPrimary.withValues(alpha: 0.16),
    canvasColor: AppColors.panel,
    textTheme: textTheme.apply(
      bodyColor: AppColors.textPrimary,
      displayColor: AppColors.textPrimary,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeSlidePageTransitionsBuilder(),
        TargetPlatform.iOS: FadeSlidePageTransitionsBuilder(),
        TargetPlatform.windows: FadeSlidePageTransitionsBuilder(),
        TargetPlatform.macOS: FadeSlidePageTransitionsBuilder(),
        TargetPlatform.linux: FadeSlidePageTransitionsBuilder(),
        TargetPlatform.fuchsia: FadeSlidePageTransitionsBuilder(),
      },
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFF1A1630),
      // Filete dorado debajo de la barra.
      shape: Border(bottom: BorderSide(color: Color(0x80D9B35A), width: 1.5)),

      foregroundColor: AppColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: _heading,
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: AppColors.textPrimary,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xFFF97316),
        foregroundColor: Colors.white,
        disabledBackgroundColor: AppColors.panel,
        disabledForegroundColor: AppColors.lavender,
        minimumSize: bigButtonSize,
        textStyle: const TextStyle(
          fontFamily: _heading,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        // Mismo borde negro grueso y esquinas del botón "3D chunky".
        side: const BorderSide(color: Color(0xFF0B0B0B), width: 3),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.textPrimary,
        disabledForegroundColor: AppColors.lavender,
        side: const BorderSide(color: AppColors.panelBorder, width: 2),
        minimumSize: bigButtonSize,
        textStyle: const TextStyle(
          fontFamily: _heading,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
        shape: bigButtonShape,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.textPrimary,
        minimumSize: const Size(minTouchTarget, minTouchTarget),
        textStyle: const TextStyle(
          fontFamily: _heading,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(minTouchTarget, minTouchTarget),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.input,
      labelStyle: const TextStyle(fontSize: 16, color: AppColors.lavender),
      hintStyle: const TextStyle(fontSize: 16, color: AppColors.lavender),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.control),
        borderSide: const BorderSide(color: AppColors.panelBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.control),
        borderSide: const BorderSide(color: AppColors.panelBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.control),
        borderSide: const BorderSide(color: AppColors.primaryEnd, width: 2),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.panel,
      selectedColor: AppColors.accent,
      side: WidgetStateBorderSide.resolveWith(
        (states) => BorderSide(
          color: states.contains(WidgetState.selected)
              ? const Color(0xFFD9B35A)
              : AppColors.panelBorder,
          width: states.contains(WidgetState.selected) ? 2 : 1,
        ),
      ),
      shape: const StadiumBorder(),
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      labelStyle: const TextStyle(fontSize: 16, color: AppColors.textPrimary),
      secondaryLabelStyle: const TextStyle(
        fontSize: 16,
        color: AppColors.textPrimary,
      ),
      checkmarkColor: AppColors.textPrimary,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: const BorderSide(color: AppColors.panelBorder, width: 1.5),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.input,
      contentTextStyle: const TextStyle(
        fontSize: 16,
        color: AppColors.textPrimary,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.control),
        side: const BorderSide(color: AppColors.panelBorder),
      ),
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: AppColors.orange,
      unselectedLabelColor: AppColors.lavender,
      indicatorColor: AppColors.orange,
      dividerColor: AppColors.panelBorder,
      labelStyle: TextStyle(
        fontFamily: _heading,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
      unselectedLabelStyle: TextStyle(
        fontFamily: _heading,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.panelBorder),
  );
}
