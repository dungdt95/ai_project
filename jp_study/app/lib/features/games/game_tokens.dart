import 'package:flutter/material.dart';

import '../../data/games/kanji_wall.dart';

/// Màu ngữ nghĩa có tên của các trò chơi M9 (DEV_RULES §8.11: đặt trong 1 file token, có biến thể tối/sáng).
abstract final class GameColors {
  /// Màu nền ô Kanji theo mức nhớ: xám → vàng → xanh dương → xanh ngọc.
  static Color tier(KanjiTier tier, ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    return switch (tier) {
      KanjiTier.unseen => scheme.surfaceContainerHighest,
      KanjiTier.learning => dark ? const Color(0xFF8A6D00) : const Color(0xFFFFD54F),
      KanjiTier.recalled => dark ? const Color(0xFF1F5FA8) : const Color(0xFF64B5F6),
      KanjiTier.mastered => dark ? const Color(0xFF00796B) : const Color(0xFF4DB6AC),
    };
  }

  /// Màu chữ đọc được trên [background] (tự chọn đen/trắng theo độ sáng nền).
  static Color onColor(Color background) =>
      ThemeData.estimateBrightnessForColor(background) == Brightness.dark ? Colors.white : Colors.black87;

  /// Đáp án đúng/sai trong trò chơi tính giờ.
  static Color correct(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark ? const Color(0xFF2E7D32) : const Color(0xFFA5D6A7);

  static Color wrong(ColorScheme scheme) => scheme.errorContainer;
}
