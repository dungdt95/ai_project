import 'package:sqflite/sqflite.dart';

/// Tên file DB và phiên bản schema mới nhất.
const String kDatabaseName = 'quanlychitieu.db';
const int kDatabaseVersion = 2;

/// Mỗi bước `vN-1 → vN`. Không sửa bước đã phát hành; thay đổi schema = thêm bước mới
/// rồi tăng [kDatabaseVersion].
final Map<int, Future<void> Function(Database db)> _migrations = {
  1: _migrateToV1,
  2: _migrateToV2,
};

Future<void> onConfigure(Database db) => db.execute('PRAGMA foreign_keys = ON');

/// Cài mới: dựng schema bằng chính các bước migration rồi seed dữ liệu mặc định.
Future<void> onCreate(Database db, int version) async {
  for (var v = 1; v <= version; v++) {
    await _migrations[v]!(db);
  }
  await seedData(db);
}

Future<void> onUpgrade(Database db, int oldVersion, int newVersion) async {
  for (var v = oldVersion + 1; v <= newVersion; v++) {
    await _migrations[v]!(db);
  }
}

Future<void> _migrateToV1(Database db) async {
  await db.execute('''
    CREATE TABLE categories (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      type TEXT NOT NULL,
      icon TEXT,
      color TEXT,
      is_default INTEGER DEFAULT 0
    )
  ''');

  await db.execute('''
    CREATE TABLE transactions (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      type TEXT NOT NULL,
      amount REAL NOT NULL,
      category_id INTEGER NOT NULL,
      date TEXT NOT NULL,
      note TEXT,
      payment_method TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      FOREIGN KEY (category_id) REFERENCES categories(id)
    )
  ''');

  await db.execute('''
    CREATE TABLE banks (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      code TEXT UNIQUE NOT NULL,
      name TEXT NOT NULL,
      logo TEXT
    )
  ''');

  await db.execute('''
    CREATE TABLE bank_deposits (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      bank_id INTEGER NOT NULL,
      amount REAL NOT NULL,
      interest_rate REAL,
      start_date TEXT NOT NULL,
      due_date TEXT NOT NULL,
      term_months INTEGER,
      status TEXT DEFAULT 'active',
      note TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      FOREIGN KEY (bank_id) REFERENCES banks(id)
    )
  ''');

  await db.execute('''
    CREATE TABLE borrowers (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      phone TEXT,
      note TEXT
    )
  ''');

  await db.execute('''
    CREATE TABLE loans (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      borrower_id INTEGER NOT NULL,
      amount REAL NOT NULL,
      loan_date TEXT NOT NULL,
      expected_return_date TEXT NOT NULL,
      interest_rate REAL DEFAULT 0,
      status TEXT DEFAULT 'unpaid',
      note TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      FOREIGN KEY (borrower_id) REFERENCES borrowers(id)
    )
  ''');

  await db.execute('''
    CREATE TABLE loan_payments (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      loan_id INTEGER NOT NULL,
      amount REAL NOT NULL,
      paid_date TEXT NOT NULL,
      note TEXT,
      FOREIGN KEY (loan_id) REFERENCES loans(id) ON DELETE CASCADE
    )
  ''');

  await db.execute('''
    CREATE TABLE settings (
      key TEXT PRIMARY KEY,
      value TEXT
    )
  ''');
}

Future<void> _migrateToV2(Database db) async {
  await db.execute('''
    CREATE TABLE calendar_notes (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      date TEXT NOT NULL,
      title TEXT NOT NULL,
      content TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
  ''');
  await db.execute('CREATE INDEX idx_calendar_notes_date ON calendar_notes(date)');
}

Future<void> seedData(Database db) async {
  const expenseCategories = [
    {'name': 'Ăn uống', 'icon': 'restaurant', 'color': '#F44336'},
    {'name': 'Đi lại', 'icon': 'directions_car', 'color': '#FF9800'},
    {'name': 'Mua sắm', 'icon': 'shopping_bag', 'color': '#9C27B0'},
    {'name': 'Hóa đơn', 'icon': 'receipt', 'color': '#3F51B5'},
    {'name': 'Giải trí', 'icon': 'movie', 'color': '#E91E63'},
    {'name': 'Sức khỏe', 'icon': 'local_hospital', 'color': '#F44336'},
    {'name': 'Học tập', 'icon': 'school', 'color': '#2196F3'},
    {'name': 'Khác', 'icon': 'more_horiz', 'color': '#9E9E9E'},
  ];
  for (final c in expenseCategories) {
    await db.insert('categories', {...c, 'type': 'expense', 'is_default': 1});
  }

  const incomeCategories = [
    {'name': 'Lương', 'icon': 'payments', 'color': '#4CAF50'},
    {'name': 'Thưởng', 'icon': 'card_giftcard', 'color': '#8BC34A'},
    {'name': 'Đầu tư', 'icon': 'trending_up', 'color': '#009688'},
    {'name': 'Quà tặng', 'icon': 'redeem', 'color': '#FF4081'},
    {'name': 'Khác', 'icon': 'more_horiz', 'color': '#9E9E9E'},
  ];
  for (final c in incomeCategories) {
    await db.insert('categories', {...c, 'type': 'income', 'is_default': 1});
  }

  await db.insert('banks', {'code': 'MB', 'name': 'Ngân hàng Quân Đội (MB)', 'logo': 'mb'});
  await db.insert('banks', {'code': 'TPB', 'name': 'TPBank', 'logo': 'tpb'});
  await db.insert('banks', {'code': 'TCB', 'name': 'Techcombank', 'logo': 'tcb'});

  await db.insert('settings', {'key': 'theme', 'value': 'light'});
  await db.insert('settings', {'key': 'due_reminder_days', 'value': '3'});
  await db.insert('settings', {'key': 'pin_enabled', 'value': 'false'});
}

/// Chỉnh dữ liệu sau khi restore từ backup của phiên bản cũ hơn. Phase 1: chưa có gì
/// cần sửa; các phiên bản schema sau bổ sung vào đây (vd. seed ví cho backup v2).
class SchemaFixups {
  static Future<void> afterRestore(DatabaseExecutor db, int fromVersion) async {}
}
