/// Lỗi dữ liệu (JSON/DB/asset) sai định dạng; [message] là tiếng Việt, hiển thị được.
class DataFormatException implements Exception {
  const DataFormatException(this.message);

  final String message;

  @override
  String toString() => 'DataFormatException: $message';
}

/// Đọc từng trường của một object JSON có kiểm kiểu; [context] là tên đối tượng
/// để thông báo lỗi dễ hiểu (ví dụ "danh mục 'plant'").
class JsonReader {
  JsonReader(this.json, this.context);

  /// Ép [value] thành object JSON hoặc ném [DataFormatException].
  factory JsonReader.of(Object? value, String context) {
    if (value is Map) {
      final map = <String, Object?>{};
      for (final e in value.entries) {
        final k = e.key;
        if (k is! String) {
          throw DataFormatException('Dữ liệu $context có khoá không hợp lệ.');
        }
        map[k] = e.value;
      }
      return JsonReader(map, context);
    }
    throw DataFormatException('Dữ liệu $context phải là một đối tượng.');
  }

  final Map<String, Object?> json;
  final String context;

  Never _bad(String key, String expected) => throw DataFormatException(
    'Trường "$key" của $context phải là $expected.',
  );

  String string(String key) {
    final v = json[key];
    if (v is String) return v;
    _bad(key, 'chuỗi');
  }

  /// Chuỗi không rỗng (sau khi cắt khoảng trắng).
  String nonEmptyString(String key) {
    final v = string(key);
    if (v.trim().isEmpty) {
      throw DataFormatException(
        'Trường "$key" của $context không được để trống.',
      );
    }
    return v;
  }

  String? optString(String key) {
    final v = json[key];
    if (v == null) return null;
    if (v is String) return v;
    _bad(key, 'chuỗi');
  }

  int integer(String key) {
    final v = json[key];
    if (v is int) return v;
    if (v is double && v == v.truncateToDouble()) return v.toInt();
    _bad(key, 'số nguyên');
  }

  int? optInt(String key) {
    if (json[key] == null) return null;
    return integer(key);
  }

  bool boolean(String key, {bool? orElse}) {
    final v = json[key];
    if (v is bool) return v;
    if (v == null && orElse != null) return orElse;
    _bad(key, 'đúng/sai');
  }

  /// Danh sách chuỗi; thiếu → [] (khi [required] = false).
  List<String> stringList(String key, {bool required = false}) {
    final v = json[key];
    if (v == null && !required) return const [];
    if (v is List && v.every((e) => e is String)) {
      return List<String>.unmodifiable(v.cast<String>());
    }
    _bad(key, 'danh sách chuỗi');
  }

  List<Object?> list(String key, {bool required = true}) {
    final v = json[key];
    if (v == null && !required) return const [];
    if (v is List) return v;
    _bad(key, 'danh sách');
  }

  Map<String, Object?>? optMap(String key) {
    final v = json[key];
    if (v == null) return null;
    return JsonReader.of(v, 'trường "$key" của $context').json;
  }
}
