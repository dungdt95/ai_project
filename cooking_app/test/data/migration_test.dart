import 'dart:io';

import 'package:cooking_app/core/database/app_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late String path;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('bepnha_mig');
    path = p.join(dir.path, 'bepnha.db');
  });

  tearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // Windows có thể còn giữ file một lúc; thư mục tạm không quan trọng.
    }
  });

  /// Tạo DB đúng schema v1 của Phase 1 kèm dữ liệu.
  Future<void> createV1() async {
    final db = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute('''
CREATE TABLE recipes(
  id TEXT PRIMARY KEY,
  source TEXT NOT NULL,
  title TEXT NOT NULL,
  search_text TEXT NOT NULL,
  category TEXT NOT NULL,
  difficulty TEXT NOT NULL,
  total_minutes INTEGER NOT NULL,
  meal_types TEXT NOT NULL,
  is_favorite INTEGER NOT NULL DEFAULT 0,
  data_json TEXT NOT NULL,
  created_at_ms INTEGER NOT NULL,
  updated_at_ms INTEGER NOT NULL
)''');
          await db.execute('''
CREATE TABLE cooking_logs(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  recipe_id TEXT NOT NULL,
  cooked_at_ms INTEGER NOT NULL,
  servings INTEGER NOT NULL
)''');
        },
      ),
    );
    await db.insert('recipes', {
      'id': 'ai-1',
      'source': 'ai_saved',
      'title': 'Món cũ',
      'search_text': 'mon cu',
      'category': 'man',
      'difficulty': 'easy',
      'total_minutes': 30,
      'meal_types': 'lunch',
      'is_favorite': 1,
      'data_json': '{}',
      'created_at_ms': 1,
      'updated_at_ms': 2,
    });
    await db.insert('cooking_logs', {
      'recipe_id': 'ai-1',
      'cooked_at_ms': 1000,
      'servings': 4,
    });
    await db.close();
  }

  test(
    'mở DB v1 bằng code mới nhất: dữ liệu cũ còn, bảng/cột v2 dùng được',
    () async {
      await createV1();

      final app = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: path,
      );
      final db = app.db;
      expect(AppDatabase.schemaVersion, 3);
      expect(await db.getVersion(), 3);

      // Dữ liệu cũ nguyên vẹn.
      final recipes = await db.query('recipes');
      expect(recipes, hasLength(1));
      expect(recipes.first['title'], 'Món cũ');
      expect(recipes.first['is_favorite'], 1);
      final logs = await db.query('cooking_logs');
      expect(logs, hasLength(1));
      expect(logs.first['servings'], 4);
      expect(logs.first['photo_path'], isNull);
      expect(logs.first['rating'], isNull);

      // Cột mới của cooking_logs ghi được.
      await db.update('cooking_logs', {
        'photo_path': 'journal/1.jpg',
        'rating': 5,
        'note': 'bớt đường',
        'ai_feedback': 'đẹp',
      });
      final updated = (await db.query('cooking_logs')).first;
      expect(updated['rating'], 5);
      expect(updated['note'], 'bớt đường');

      // Bảng mới dùng được.
      await db.insert('pantry_items', {
        'id': 'p1',
        'name': 'Trứng',
        'name_key': 'trung',
        'quantity': 6.0,
        'unit': 'quả',
        'category': 'thit_ca',
        'added_at_ms': 1,
        'expires_at_ms': 2,
        'notification_id': 2001,
      });
      await db.insert('meal_plan_entries', {
        'id': 'm1',
        'date': '2026-12-03',
        'meal': 'lunch',
        'recipe_id': 'ai-1',
        'servings': 4,
        'created_at_ms': 1,
      });
      await db.insert('shopping_items', {
        'id': 's1',
        'name': 'Hành',
        'name_key': 'hanh',
        'category': 'rau_cu',
        'source': 'plan',
        'created_at_ms': 1,
      });
      expect(await db.query('pantry_items'), hasLength(1));
      expect(await db.query('meal_plan_entries'), hasLength(1));
      final shop = (await db.query('shopping_items')).first;
      expect(shop['checked'], 0);
      expect(shop['unit'], '');

      // Index đã tạo.
      final idx = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index' AND name IN "
        "('idx_meal_plan_date', 'idx_pantry_expires')",
      );
      expect(idx, hasLength(2));
      await app.close();

      // Mở lại lần 2: không migrate lại, dữ liệu vẫn đủ.
      final again = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: path,
      );
      expect(await again.db.query('pantry_items'), hasLength(1));
      await again.close();
    },
  );

  /// Tạo DB đúng schema v2 (Phase 2) kèm dữ liệu ở mọi bảng.
  Future<void> createV2() async {
    final db = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, _) async {
          await db.execute('''
CREATE TABLE recipes(
  id TEXT PRIMARY KEY,
  source TEXT NOT NULL,
  title TEXT NOT NULL,
  search_text TEXT NOT NULL,
  category TEXT NOT NULL,
  difficulty TEXT NOT NULL,
  total_minutes INTEGER NOT NULL,
  meal_types TEXT NOT NULL,
  is_favorite INTEGER NOT NULL DEFAULT 0,
  data_json TEXT NOT NULL,
  created_at_ms INTEGER NOT NULL,
  updated_at_ms INTEGER NOT NULL
)''');
          await db.execute('''
CREATE TABLE cooking_logs(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  recipe_id TEXT NOT NULL,
  cooked_at_ms INTEGER NOT NULL,
  servings INTEGER NOT NULL,
  photo_path TEXT,
  rating INTEGER,
  note TEXT,
  ai_feedback TEXT
)''');
          await db.execute('''
CREATE TABLE pantry_items(
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  name_key TEXT NOT NULL,
  quantity REAL,
  unit TEXT NOT NULL DEFAULT '',
  category TEXT NOT NULL,
  added_at_ms INTEGER NOT NULL,
  expires_at_ms INTEGER,
  notification_id INTEGER
)''');
          await db.execute('''
CREATE TABLE meal_plan_entries(
  id TEXT PRIMARY KEY,
  date TEXT NOT NULL,
  meal TEXT NOT NULL,
  recipe_id TEXT NOT NULL,
  servings INTEGER NOT NULL,
  created_at_ms INTEGER NOT NULL
)''');
          await db.execute('''
CREATE TABLE shopping_items(
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  name_key TEXT NOT NULL,
  quantity REAL,
  unit TEXT NOT NULL DEFAULT '',
  category TEXT NOT NULL,
  checked INTEGER NOT NULL DEFAULT 0,
  source TEXT NOT NULL,
  created_at_ms INTEGER NOT NULL
)''');
          await db.execute(
            'CREATE INDEX idx_meal_plan_date ON meal_plan_entries(date)',
          );
          await db.execute(
            'CREATE INDEX idx_pantry_expires ON pantry_items(expires_at_ms)',
          );
        },
      ),
    );
    await db.insert('recipes', {
      'id': 'ai-9',
      'source': 'ai_saved',
      'title': 'Món AI',
      'search_text': 'mon ai',
      'category': 'man',
      'difficulty': 'easy',
      'total_minutes': 30,
      'meal_types': 'lunch',
      'is_favorite': 1,
      'data_json': '{}',
      'created_at_ms': 1,
      'updated_at_ms': 2,
    });
    await db.insert('cooking_logs', {
      'recipe_id': 'builtin-com-trang',
      'cooked_at_ms': 1700000000000,
      'servings': 4,
      'photo_path': 'journal/1.jpg',
      'rating': 5,
      'note': 'cơm dẻo',
      'ai_feedback': 'ngon',
    });
    await db.insert('pantry_items', {
      'id': 'p1',
      'name': 'Trứng',
      'name_key': 'trung',
      'quantity': 6.0,
      'unit': 'quả',
      'category': 'thit_ca',
      'added_at_ms': 1,
      'expires_at_ms': 2,
      'notification_id': 2001,
    });
    await db.insert('meal_plan_entries', {
      'id': 'm1',
      'date': '2026-12-03',
      'meal': 'lunch',
      'recipe_id': 'ai-9',
      'servings': 4,
      'created_at_ms': 1,
    });
    await db.insert('shopping_items', {
      'id': 's1',
      'name': 'Hành',
      'name_key': 'hanh',
      'category': 'rau_cu',
      'checked': 1,
      'source': 'manual',
      'created_at_ms': 1,
    });
    await db.close();
  }

  test('mở DB v2 có dữ liệu bằng code v3: mọi bảng Phase 2 nguyên vẹn, skill_progress dùng được', () async {
    await createV2();

    final app = await AppDatabase.open(factory: databaseFactoryFfi, path: path);
    final db = app.db;
    expect(await db.getVersion(), 3);

    final recipe = (await db.query('recipes')).single;
    expect(recipe['title'], 'Món AI');
    expect(recipe['is_favorite'], 1);
    final log = (await db.query('cooking_logs')).single;
    expect(log['rating'], 5);
    expect(log['note'], 'cơm dẻo');
    expect(log['photo_path'], 'journal/1.jpg');
    expect(log['ai_feedback'], 'ngon');
    final pantry = (await db.query('pantry_items')).single;
    expect(pantry['notification_id'], 2001);
    expect(pantry['quantity'], 6.0);
    final plan = (await db.query('meal_plan_entries')).single;
    expect(plan['date'], '2026-12-03');
    expect((await db.query('shopping_items')).single['checked'], 1);

    // Bảng mới rỗng, ghi/đọc được, khoá chính chặn trùng.
    expect(await db.query('skill_progress'), isEmpty);
    await db.insert('skill_progress', {
      'skill_id': 'nau-com',
      'completed_at_ms': 5,
      'method': 'cooked',
    });
    await expectLater(
      db.insert('skill_progress', {
        'skill_id': 'nau-com',
        'completed_at_ms': 6,
        'method': 'manual',
      }),
      throwsA(isA<DatabaseException>()),
    );
    await app.close();

    // Mở lại: không migrate lại, dữ liệu cả hai phía còn đủ.
    final again = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: path,
    );
    expect(await again.db.query('skill_progress'), hasLength(1));
    expect(await again.db.query('cooking_logs'), hasLength(1));
    expect(await again.db.query('pantry_items'), hasLength(1));
    await again.close();
  });

  test('nâng thẳng từ v1 lên v3 qua cả hai nhánh migration', () async {
    await createV1();
    final app = await AppDatabase.open(factory: databaseFactoryFfi, path: path);
    expect(await app.db.getVersion(), 3);
    expect(await app.db.query('skill_progress'), isEmpty);
    expect(await app.db.query('pantry_items'), isEmpty);
    expect(await app.db.query('recipes'), hasLength(1));
    await app.close();
  });

  test('DB tạo mới ở v3 có đủ bảng và cột', () async {
    final app = await AppDatabase.open(factory: databaseFactoryFfi, path: path);
    final tables = [
      for (final r in await app.db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      ))
        r['name'],
    ];
    expect(
      tables,
      containsAll([
        'recipes',
        'cooking_logs',
        'pantry_items',
        'meal_plan_entries',
        'shopping_items',
        'skill_progress',
      ]),
    );
    final cols = [
      for (final r in await app.db.rawQuery('PRAGMA table_info(cooking_logs)'))
        r['name'],
    ];
    expect(cols, containsAll(['photo_path', 'rating', 'note', 'ai_feedback']));
    await app.close();
  });
}
