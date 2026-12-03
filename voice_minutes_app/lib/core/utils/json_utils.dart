import 'dart:convert';

/// Tiện ích parse JSON an toàn cho dữ liệu trả về từ Gemini và SQLite.
abstract final class JsonUtils {
  /// Loại bỏ markdown code fences (ví dụ ` ```json ... ``` ` hoặc ` ``` ... ``` `).
  static String stripCodeFences(String raw) {
    var trimmed = raw.trim();
    if (trimmed.startsWith('```')) {
      final firstNewline = trimmed.indexOf('\n');
      if (firstNewline != -1) {
        trimmed = trimmed.substring(firstNewline + 1);
      } else {
        trimmed = trimmed.replaceFirst(RegExp(r'^```[a-zA-Z]*'), '');
      }
      final lastFence = trimmed.lastIndexOf('```');
      if (lastFence != -1) {
        trimmed = trimmed.substring(0, lastFence);
      }
    }
    return trimmed.trim();
  }

  /// Decode một chuỗi JSON object an toàn (tự bóc markdown fences và fallback tìm `{...}`).
  static Map<String, dynamic> decodeJsonObject(String raw) {
    final cleaned = stripCodeFences(raw);
    try {
      final decoded = jsonDecode(cleaned);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      // Fallback: thử cắt phần từ dấu `{` đầu tiên tới dấu `}` cuối cùng.
      final start = cleaned.indexOf('{');
      final end = cleaned.lastIndexOf('}');
      if (start != -1 && end > start) {
        final slice = cleaned.substring(start, end + 1);
        final decoded = jsonDecode(slice);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      }
      rethrow;
    }
    throw const FormatException('Dữ liệu JSON không phải đối tượng (Map).');
  }

  static List<String> stringList(dynamic value) {
    if (value is! List) return const [];
    return value
        .map((e) => e?.toString().trim() ?? '')
        .where((e) => e.isNotEmpty)
        .toList();
  }

  static int parseInt(dynamic value, {int fallback = 0}) {
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) {
      return int.tryParse(value.trim()) ??
          double.tryParse(value.trim())?.round() ??
          fallback;
    }
    return fallback;
  }

  static double parseDouble(dynamic value, {double fallback = 0.0}) {
    if (value is double) return value;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim()) ?? fallback;
    return fallback;
  }

  static bool parseBool(dynamic value, {bool fallback = false}) {
    if (value is bool) return value;
    if (value is int) return value != 0;
    if (value is String) {
      final lower = value.trim().toLowerCase();
      if (lower == 'true' || lower == '1') return true;
      if (lower == 'false' || lower == '0') return false;
    }
    return fallback;
  }

  static String? nullableString(dynamic value) {
    if (value == null) return null;
    final str = value.toString().trim();
    return str.isEmpty ? null : str;
  }
}
