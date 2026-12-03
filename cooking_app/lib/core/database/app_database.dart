import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Mở `bepnha.db`. Migration chỉ cộng dồn: tăng [schemaVersion] và thêm nhánh trong [_onUpgrade].
class AppDatabase {
  AppDatabase._(this.db);

  static const int schemaVersion = 3;
  static const String fileName = 'bepnha.db';

  final Database db;

  /// [factory] / [path] cho phép test dùng sqflite_common_ffi (in-memory).
  static Future<AppDatabase> open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final f = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await f.getDatabasesPath(), fileName);
    final db = await f.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
    return AppDatabase._(db);
  }

  static Future<void> _onCreate(Database db, int version) async {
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
    if (version >= 2) await _migrateToV2(db);
    if (version >= 3) await _migrateToV3(db);
  }

  static Future<void> _onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) await _migrateToV2(db);
    if (oldVersion < 3) await _migrateToV3(db);
  }

  /// v2 (PLAN_PHASE2 §2): tạo đủ bảng cho M5–M7 một lần; chỉ CREATE/ALTER ADD COLUMN.
  static Future<void> _migrateToV2(Database db) async {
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
    await db.execute('ALTER TABLE cooking_logs ADD COLUMN photo_path TEXT');
    await db.execute('ALTER TABLE cooking_logs ADD COLUMN rating INTEGER');
    await db.execute('ALTER TABLE cooking_logs ADD COLUMN note TEXT');
    await db.execute('ALTER TABLE cooking_logs ADD COLUMN ai_feedback TEXT');
    await db.execute(
      'CREATE INDEX idx_meal_plan_date ON meal_plan_entries(date)',
    );
    await db.execute(
      'CREATE INDEX idx_pantry_expires ON pantry_items(expires_at_ms)',
    );
  }

  /// v3 (PLAN_PHASE3 §3): chỉ CREATE TABLE tiến độ học; không đụng bảng cũ.
  static Future<void> _migrateToV3(Database db) async {
    await db.execute('''
CREATE TABLE skill_progress(
  skill_id TEXT PRIMARY KEY,
  completed_at_ms INTEGER NOT NULL,
  method TEXT NOT NULL
)''');
  }

  Future<void> close() => db.close();
}
