import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Mở và khởi tạo cơ sở dữ liệu `appraisal.db` (PLAN §3.2).
///
/// Thời gian lưu epoch ms. Đổi schema: tăng [version] và thêm bước cộng dồn
/// bằng `onUpgrade`; không sửa [_createV1] đã phát hành.
class AppDatabase {
  const AppDatabase._();

  static const int version = 1;
  static const String fileName = 'appraisal.db';

  /// [factory] và [path] cho phép test dùng `sqflite_common_ffi` + `inMemoryDatabasePath`.
  static Future<Database> open({DatabaseFactory? factory, String? path}) async {
    final f = factory ?? databaseFactory;
    final resolved = path ?? p.join(await f.getDatabasesPath(), fileName);
    return f.openDatabase(
      resolved,
      options: OpenDatabaseOptions(
        version: version,
        // Bật khoá ngoại cho mọi kết nối (SQLite mặc định tắt).
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) => _createV1(db),
      ),
    );
  }

  static Future<void> _createV1(Database db) async {
    await db.execute('''
      CREATE TABLE items(
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL DEFAULT '',
        category_id TEXT NOT NULL,
        notes TEXT NOT NULL DEFAULT '',
        tags TEXT NOT NULL DEFAULT '[]',
        is_favorite INTEGER NOT NULL DEFAULT 0,
        purchase_price INTEGER,
        purchase_currency TEXT,
        latest_check_id TEXT,
        status_label TEXT,
        search_text TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE checks(
        id TEXT PRIMARY KEY,
        item_id TEXT NOT NULL REFERENCES items(id) ON DELETE CASCADE,
        state TEXT NOT NULL,
        context_json TEXT NOT NULL DEFAULT '{}',
        model TEXT,
        prompt_version TEXT,
        identify_json TEXT,
        result_json TEXT,
        price_json TEXT,
        policy_notes TEXT,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE check_photos(
        id TEXT PRIMARY KEY,
        check_id TEXT NOT NULL REFERENCES checks(id) ON DELETE CASCADE,
        slot_id TEXT,
        file_name TEXT NOT NULL,
        width INTEGER NOT NULL,
        height INTEGER NOT NULL,
        quality_json TEXT NOT NULL DEFAULT '{"sharpness":0,"brightness":0,"overexposedRatio":0,"shortSide":0,"issues":[]}',
        sort_order INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE chat_messages(
        id TEXT PRIMARY KEY,
        item_id TEXT NOT NULL REFERENCES items(id) ON DELETE CASCADE,
        role TEXT NOT NULL,
        text TEXT NOT NULL,
        photo_ids TEXT NOT NULL DEFAULT '[]',
        created_at INTEGER NOT NULL
      )''');
    await db.execute('CREATE INDEX idx_items_updated ON items(updated_at)');
    await db.execute('CREATE INDEX idx_checks_item ON checks(item_id)');
    await db.execute(
      'CREATE INDEX idx_check_photos_check ON check_photos(check_id)',
    );
    await db.execute(
      'CREATE INDEX idx_chat_messages_item ON chat_messages(item_id)',
    );
  }
}
