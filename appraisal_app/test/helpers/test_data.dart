import 'package:appraisal_app/core/database/app_database.dart';
import 'package:appraisal_app/models/category.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// DB in-memory dùng schema thật của app.
Future<Database> openTestDb() {
  sqfliteFfiInit();
  return AppDatabase.open(
    factory: databaseFactoryFfi,
    path: inMemoryDatabasePath,
  );
}

/// JSON danh mục tối thiểu hợp lệ; test chỉnh sửa bản sao để tạo ca lỗi.
Map<String, Object?> validCategoryJson({String id = 'c1'}) => {
  'id': id,
  'name': 'Danh mục $id',
  'icon': 'category',
  'modules': ['identify', 'health'],
  'optionalModules': ['authenticity'],
  'aiHints': 'gợi ý',
  'slots': [
    {'id': 's1', 'title': 'Ô 1', 'tip': 'mẹo', 'required': true},
    {'id': 's2', 'title': 'Ô 2', 'tip': '', 'required': false},
  ],
  'questions': [
    {
      'id': 'q_choice',
      'label': 'Chọn',
      'type': 'choice',
      'options': ['a', 'b'],
    },
    {
      'id': 'q_multi',
      'label': 'Nhiều',
      'type': 'multi',
      'options': ['x', 'y'],
    },
    {'id': 'q_text', 'label': 'Chữ', 'type': 'text'},
    {
      'id': 'q_bool',
      'label': 'Có?',
      'type': 'bool',
      'enablesModule': 'authenticity',
    },
  ],
};

Map<String, Object?> catalogJson(List<Map<String, Object?>> categories) => {
  'version': 1,
  'categories': categories,
};

/// Danh mục giả cho widget test.
Category fakeCategory({String id = 'c1'}) =>
    Category.fromJson(validCategoryJson(id: id));
CategoryCatalog fakeCatalog() => CategoryCatalog.fromJson(
  catalogJson([validCategoryJson(id: 'c1'), validCategoryJson(id: 'c2')]),
);
