import 'dart:convert';

import '../models/category.dart';
import '../models/json_reader.dart';

/// Đọc và kiểm tra `assets/categories/categories.json`; kết quả được lưu tạm.
class CategoryRepository {
  CategoryRepository(this._loadJson);

  /// Trả về nội dung file JSON (thường là `rootBundle.loadString`).
  final Future<String> Function() _loadJson;

  CategoryCatalog? _cache;

  Future<CategoryCatalog> load() async {
    final cached = _cache;
    if (cached != null) return cached;
    final text = await _loadJson();
    final Object? raw;
    try {
      raw = jsonDecode(text);
    } on FormatException {
      throw const DataFormatException(
        'File danh mục (categories.json) bị hỏng.',
      );
    }
    return _cache = CategoryCatalog.fromJson(raw);
  }
}
