/// Bộ helper đọc JSON an toàn, tuyệt đối không dùng `!` trên dữ liệu ngoài.
String readString(Map<String, dynamic> json, String key,
    {String fallback = ''}) {
  final v = json[key];
  if (v is String) return v;
  if (v is num || v is bool) return v.toString();
  return fallback;
}

int readInt(Map<String, dynamic> json, String key, {int fallback = 0}) {
  final v = json[key];
  if (v is int) return v;
  if (v is num) return v.round();
  if (v is String) return int.tryParse(v.trim()) ?? fallback;
  return fallback;
}

double readDouble(Map<String, dynamic> json, String key,
    {double fallback = 0.0}) {
  final v = json[key];
  if (v is double) return v;
  if (v is num) return v.toDouble();
  if (v is String) {
    return double.tryParse(v.trim().replaceAll(',', '.')) ?? fallback;
  }
  return fallback;
}

bool readBool(Map<String, dynamic> json, String key, {bool fallback = false}) {
  final v = json[key];
  if (v is bool) return v;
  if (v is int) return v != 0;
  if (v is String) {
    final s = v.trim().toLowerCase();
    if (s == 'true' || s == '1') return true;
    if (s == 'false' || s == '0') return false;
  }
  return fallback;
}

List<String> readStringList(Map<String, dynamic> json, String key) {
  final v = json[key];
  if (v is! List) return const [];
  return [
    for (final item in v)
      if (item != null && item.toString().trim().isNotEmpty)
        item.toString().trim(),
  ];
}

List<Map<String, dynamic>> readMapList(Map<String, dynamic> json, String key) {
  final v = json[key];
  if (v is! List) return const [];
  return [
    for (final item in v)
      if (item is Map) Map<String, dynamic>.from(item),
  ];
}
