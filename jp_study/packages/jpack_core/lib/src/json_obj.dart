import 'errors.dart';

/// Bọc một object JSON để đọc có kiểm kiểu; sai kiểu/thiếu trường → ghi vào [ErrorSink]
/// (không ném `TypeError` thô) và trả giá trị mặc định để việc đọc tiếp tục.
class JsonObj {
  JsonObj(this.map, this.file, this.path, this.sink);

  /// Tạo từ giá trị JSON bất kỳ; không phải object → ghi lỗi và trả `null`.
  static JsonObj? from(Object? json, String file, String path, ErrorSink sink) {
    if (json is Map) return JsonObj(json.cast<String, Object?>(), file, path, sink);
    sink.error(file, path, 'phải là object JSON (nhận được ${typeName(json)})');
    return null;
  }

  final Map<String, Object?> map;
  final String file;
  final String path;
  final ErrorSink sink;

  String childPath(String key) => path.isEmpty ? key : '$path.$key';

  void error(String key, String message) => sink.error(file, childPath(key), message);

  String str(String key, {bool allowEmpty = false}) {
    final v = map[key];
    if (v is String) {
      if (!allowEmpty && v.trim().isEmpty) error(key, 'không được để trống');
      return v;
    }
    error(key, v == null ? 'thiếu trường bắt buộc' : 'phải là chuỗi (nhận được ${typeName(v)})');
    return '';
  }

  String? strOrNull(String key) {
    final v = map[key];
    if (v == null) return null;
    if (v is String) return v;
    error(key, 'phải là chuỗi hoặc null (nhận được ${typeName(v)})');
    return null;
  }

  int integer(String key) {
    final v = map[key];
    if (v is int) return v;
    error(key, v == null ? 'thiếu trường bắt buộc' : 'phải là số nguyên (nhận được ${typeName(v)})');
    return 0;
  }

  int? intOrNull(String key) {
    final v = map[key];
    if (v == null) return null;
    if (v is int) return v;
    error(key, 'phải là số nguyên hoặc null (nhận được ${typeName(v)})');
    return null;
  }

  int intOr(String key, int fallback) => intOrNull(key) ?? fallback;

  bool boolOr(String key, bool fallback) {
    final v = map[key];
    if (v == null) return fallback;
    if (v is bool) return v;
    error(key, 'phải là true/false (nhận được ${typeName(v)})');
    return fallback;
  }

  List<String> strList(String key, {bool required = false}) =>
      _list<String>(key, required, 'chuỗi', (v) => v is String ? v : null);

  List<int> intList(String key, {bool required = false}) =>
      _list<int>(key, required, 'số nguyên', (v) => v is int ? v : null);

  List<T> _list<T>(String key, bool required, String what, T? Function(Object?) pick) {
    final v = map[key];
    if (v == null) {
      if (required) error(key, 'thiếu trường bắt buộc');
      return const [];
    }
    if (v is! List) {
      error(key, 'phải là mảng (nhận được ${typeName(v)})');
      return const [];
    }
    final out = <T>[];
    for (var i = 0; i < v.length; i++) {
      final item = pick(v[i]);
      if (item == null) {
        error('$key[$i]', 'phải là $what (nhận được ${typeName(v[i])})');
      } else {
        out.add(item);
      }
    }
    return out;
  }

  JsonObj? obj(String key, {bool required = true}) {
    final v = map[key];
    if (v == null) {
      if (required) error(key, 'thiếu trường bắt buộc');
      return null;
    }
    return JsonObj.from(v, file, childPath(key), sink);
  }

  List<JsonObj> objList(String key, {bool required = false}) {
    final v = map[key];
    if (v == null) {
      if (required) error(key, 'thiếu trường bắt buộc');
      return const [];
    }
    if (v is! List) {
      error(key, 'phải là mảng (nhận được ${typeName(v)})');
      return const [];
    }
    final out = <JsonObj>[];
    for (var i = 0; i < v.length; i++) {
      final o = JsonObj.from(v[i], file, '${childPath(key)}[$i]', sink);
      if (o != null) out.add(o);
    }
    return out;
  }
}

String typeName(Object? v) {
  if (v == null) return 'null';
  if (v is String) return 'chuỗi';
  if (v is int) return 'số nguyên';
  if (v is double) return 'số thực';
  if (v is bool) return 'true/false';
  if (v is List) return 'mảng';
  if (v is Map) return 'object';
  return v.runtimeType.toString();
}
