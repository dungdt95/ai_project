import 'package:flutter/material.dart';

/// Mức màu ngữ nghĩa (PLAN §5): xanh = tốt/thật, cam = chú ý/nghi vấn, đỏ = khẩn cấp/giả, xám = thiếu dữ liệu.
/// Màu luôn đi kèm biểu tượng và chữ.
enum StatusTone { good, caution, danger, neutral }

/// Đoán mức màu từ nhãn trạng thái đã lưu ở `items.status_label`.
StatusTone toneForStatusLabel(String label) {
  final l = label.toLowerCase();
  if (l.contains('khẩn cấp') || l.contains('giả')) return StatusTone.danger;
  if (l.contains('có vấn đề') ||
      l.contains('cần chú ý') ||
      l.contains('nghi vấn')) {
    return StatusTone.caution;
  }
  if (l.contains('khoẻ') || l.contains('thật')) return StatusTone.good;
  return StatusTone.neutral;
}

class ToneStyle {
  const ToneStyle({
    required this.background,
    required this.foreground,
    required this.icon,
  });

  final Color background;
  final Color foreground;
  final IconData icon;
}

ToneStyle toneStyle(BuildContext context, StatusTone tone) {
  final scheme = Theme.of(context).colorScheme;
  final dark = Theme.of(context).brightness == Brightness.dark;
  switch (tone) {
    case StatusTone.good:
      return ToneStyle(
        background: scheme.primaryContainer,
        foreground: scheme.onPrimaryContainer,
        icon: Icons.check_circle_outline,
      );
    case StatusTone.caution:
      return ToneStyle(
        background: dark ? const Color(0xFF5B3A00) : const Color(0xFFFFE0B2),
        foreground: dark ? const Color(0xFFFFE0B2) : const Color(0xFF4A2F00),
        icon: Icons.warning_amber_rounded,
      );
    case StatusTone.danger:
      return ToneStyle(
        background: scheme.errorContainer,
        foreground: scheme.onErrorContainer,
        icon: Icons.error_outline,
      );
    case StatusTone.neutral:
      return ToneStyle(
        background: scheme.surfaceContainerHighest,
        foreground: scheme.onSurfaceVariant,
        icon: Icons.help_outline,
      );
  }
}
