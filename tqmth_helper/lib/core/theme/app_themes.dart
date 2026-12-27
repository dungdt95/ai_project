import 'package:flutter/material.dart';

class AppThemes {
  static const Color _seedCrimson = Color(0xFF991B1B);

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: _seedCrimson,
      brightness: Brightness.light,
      secondary: const Color(0xFFB45309),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        isDense: true,
      ),
    );
  }

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: _seedCrimson,
      brightness: Brightness.dark,
      secondary: const Color(0xFFF59E0B),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        isDense: true,
      ),
    );
  }
}

Color factionColor(String faction, ColorScheme scheme) {
  switch (faction) {
    case 'Thục':
      return const Color(0xFF15803D);
    case 'Ngô':
      return const Color(0xFFB91C1C);
    case 'Ngụy':
      return const Color(0xFF1D4ED8);
    case 'Quần':
      return const Color(0xFF7E22CE);
    default:
      return scheme.primary;
  }
}
