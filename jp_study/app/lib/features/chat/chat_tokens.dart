import 'package:flutter/material.dart';

import '../../data/chat/coach_verdict.dart';

/// Màu ngữ nghĩa có tên của chat (DEV_RULES §8.11: đặt trong 1 file token, có biến thể tối/sáng).
abstract final class ChatColors {
  /// Nền dòng ✅ (câu đúng) và ❌ (câu sai) trong tin nhắn của Sensei.
  static Color rightBackground(ColorScheme s) =>
      s.brightness == Brightness.dark ? const Color(0xFF1B3A1F) : const Color(0xFFE3F4E4);

  static Color wrongBackground(ColorScheme s) =>
      s.brightness == Brightness.dark ? const Color(0xFF4A1F1F) : const Color(0xFFFBE4E4);

  static Color rightForeground(ColorScheme s) =>
      s.brightness == Brightness.dark ? const Color(0xFFA5D6A7) : const Color(0xFF1B5E20);

  static Color wrongForeground(ColorScheme s) =>
      s.brightness == Brightness.dark ? const Color(0xFFEF9A9A) : const Color(0xFFB71C1C);
}

/// Màu nhãn đánh giá của Sentence Coach (xanh = Đúng, vàng = Gần đúng, đỏ = Sai).
abstract final class CoachColors {
  static Color background(ColorScheme s, CoachVerdict v) => switch (v) {
    CoachVerdict.correct => ChatColors.rightBackground(s),
    CoachVerdict.wrong => ChatColors.wrongBackground(s),
    CoachVerdict.close => s.brightness == Brightness.dark ? const Color(0xFF4A3B12) : const Color(0xFFFFF1CC),
  };

  static Color foreground(ColorScheme s, CoachVerdict v) => switch (v) {
    CoachVerdict.correct => ChatColors.rightForeground(s),
    CoachVerdict.wrong => ChatColors.wrongForeground(s),
    CoachVerdict.close => s.brightness == Brightness.dark ? const Color(0xFFFFD54F) : const Color(0xFF7A5200),
  };
}
