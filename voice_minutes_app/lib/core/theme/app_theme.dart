import 'package:flutter/material.dart';

/// Giao diện Material 3 tối ưu cho việc đọc biên bản cuộc họp & phụ đề đa ngôn ngữ.
abstract final class AppTheme {
  static const Color _seedColor = Color(0xFF1E56D9);

  static ThemeData light() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: _seedColor,
      brightness: Brightness.light,
      surface: const Color(0xFFF8FAFC),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: const Color(0xFFF4F6FA),
      appBarTheme: AppBarTheme(
        backgroundColor: const Color(0xFFF8FAFC),
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colorScheme.outlineVariant.withAlpha(140)),
        ),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        elevation: 3,
        indicatorColor: colorScheme.primaryContainer,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
    );
  }

  static ThemeData dark() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: _seedColor,
      brightness: Brightness.dark,
      surface: const Color(0xFF121620),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: const Color(0xFF0D1119),
      appBarTheme: AppBarTheme(
        backgroundColor: const Color(0xFF121620),
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: const Color(0xFF181E2B),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colorScheme.outlineVariant.withAlpha(100)),
        ),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF181E2B),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF141925),
        elevation: 3,
        indicatorColor: colorScheme.primaryContainer,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
    );
  }

  /// Màu badge cho từng ngôn ngữ (`VI`, `JA`, `EN`).
  static Color languageBadgeColor(String code, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    switch (code.toLowerCase()) {
      case 'vi':
        return isDark ? const Color(0xFF7F1D1D) : const Color(0xFFFEE2E2);
      case 'ja':
        return isDark ? const Color(0xFF1E3A8A) : const Color(0xFFDBEAFE);
      case 'en':
        return isDark ? const Color(0xFF065F46) : const Color(0xFFD1FAE5);
      default:
        return isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    }
  }

  static Color languageBadgeTextColor(String code, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    switch (code.toLowerCase()) {
      case 'vi':
        return isDark ? const Color(0xFFFCA5A5) : const Color(0xFF991B1B);
      case 'ja':
        return isDark ? const Color(0xFF93C5FD) : const Color(0xFF1E40AF);
      case 'en':
        return isDark ? const Color(0xFF6EE7B7) : const Color(0xFF065F46);
      default:
        return isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    }
  }
}
