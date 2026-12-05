import 'package:flutter/material.dart';

/// Kích thước vùng chạm tối thiểu cho bé.
const double kKidTouch = 80;

/// Màu nhấn pastel dùng chung.
class AppColors {
  static const orange = Color(0xFFFF9F1C);
  static const teal = Color(0xFF2EC4B6);
  static const pink = Color(0xFFFF6B9A);
  static const yellow = Color(0xFFFFD23F);
  static const correct = Color(0xFF4CAF50);
}

ThemeData buildTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.orange,
    brightness: brightness,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: isDark
        ? scheme.surface
        : Color.alphaBlend(
            AppColors.yellow.withValues(alpha: 0.12),
            scheme.surface,
          ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(kKidTouch, kKidTouch * 0.7),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        textStyle: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
      ),
    ),
  );
}
