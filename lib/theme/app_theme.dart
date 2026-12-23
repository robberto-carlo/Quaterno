import 'package:flutter/material.dart';
import 'package:margen/theme/app_palette.dart';

ThemeData buildAppTheme({bool dark = false}) {
  final p = AppPalette(dark);
  final brightness = dark ? Brightness.dark : Brightness.light;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: AppPalette.brand,
        brightness: brightness,
      ).copyWith(
        surface: p.surface,
        onSurface: p.text,
        primary: p.accent,
        onPrimary: dark ? const Color(0xff211b3d) : Colors.white,
        outline: p.border,
        onSurfaceVariant: p.secondary,
        error: p.danger,
        onError: dark ? const Color(0xff3b0d10) : Colors.white,
      );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: 'Manrope',
    scaffoldBackgroundColor: p.background,
    colorScheme: scheme,
    textTheme: TextTheme(
      bodyMedium: TextStyle(color: p.text, height: 1.45),
      bodySmall: TextStyle(color: p.secondary, height: 1.35),
      labelLarge: const TextStyle(fontWeight: FontWeight.w700),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.background,
      contentPadding: const EdgeInsets.all(16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: TextStyle(
        color: p.text,
        fontFamily: 'SpaceGrotesk',
        fontWeight: FontWeight.w600,
        fontSize: 23,
        height: 1.2,
        letterSpacing: -.4,
      ),
    ),
    datePickerTheme: DatePickerThemeData(backgroundColor: p.surface),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}
