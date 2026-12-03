import 'package:intl/intl.dart';

/// Các hàm định dạng thời lượng, ngày giờ và nhãn ngôn ngữ dùng chung.
abstract final class AppFormatters {
  static final DateFormat _dateTimeFormat = DateFormat('dd/MM/yyyy • HH:mm');
  static final DateFormat _shortTimeFormat = DateFormat('HH:mm');

  static String formatDateTime(DateTime dt) => _dateTimeFormat.format(dt);

  static String formatShortTime(DateTime dt) => _shortTimeFormat.format(dt);

  /// Định dạng mili-giây thành `MM:SS` hoặc `HH:MM:SS`.
  static String formatDurationMs(int ms, {bool forceHours = false}) {
    if (ms < 0) ms = 0;
    final totalSeconds = ms ~/ 1000;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;

    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0 || forceHours) {
      final hh = hours.toString().padLeft(2, '0');
      return '$hh:$mm:$ss';
    }
    return '$mm:$ss';
  }

  static String formatDuration(Duration d, {bool forceHours = false}) {
    return formatDurationMs(d.inMilliseconds, forceHours: forceHours);
  }

  /// Chuẩn hóa mã ngôn ngữ về `vi`, `ja`, `en`.
  static String normalizeLangCode(String? code) {
    final lower = (code ?? '').trim().toLowerCase();
    if (lower.startsWith('ja') || lower.contains('jp') || lower == 'japanese') {
      return 'ja';
    }
    if (lower.startsWith('en') || lower == 'english') {
      return 'en';
    }
    if (lower.startsWith('vi') || lower == 'vietnamese') {
      return 'vi';
    }
    return lower.isEmpty ? 'vi' : lower;
  }

  static String languageLabelVi(String code) {
    switch (normalizeLangCode(code)) {
      case 'vi':
        return 'Tiếng Việt';
      case 'ja':
        return 'Tiếng Nhật';
      case 'en':
        return 'Tiếng Anh';
      default:
        return code.toUpperCase();
    }
  }

  static String languageBadge(String code) {
    return normalizeLangCode(code).toUpperCase();
  }
}
