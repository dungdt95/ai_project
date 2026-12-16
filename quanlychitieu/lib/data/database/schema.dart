import 'package:sqflite/sqflite.dart';

/// Tên file DB và phiên bản schema mới nhất.
const String kDatabaseName = 'quanlychitieu.db';
const int kDatabaseVersion = 5;

/// Mỗi bước `vN-1 → vN`. Không sửa bước đã phát hành; thay đổi schema = thêm bước mới
/// rồi tăng [kDatabaseVersion].
final Map<int, Future<void> Function(Database db)> _migrations = {
  1: _migrateToV1,
  2: _migrateToV2,
  3: _migrateToV3,
  4: _migrateToV4,
  5: _migrateToV5,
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

/// v3: ví, chuyển tiền, ngân sách, giao dịch định kỳ. Ngân sách/định kỳ được tạo sẵn ở đây
/// (UI làm ở task sau) để không phải migration thêm một lần nữa.
Future<void> _migrateToV3(Database db) async {
  await db.execute('''
    CREATE TABLE wallets (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      type TEXT NOT NULL,
      initial_balance REAL NOT NULL DEFAULT 0,
      credit_limit REAL,
      statement_day INTEGER,
      icon TEXT,
      color TEXT,
      is_default INTEGER NOT NULL DEFAULT 0,
      is_archived INTEGER NOT NULL DEFAULT 0,
      sort_order INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL
    )
  ''');
  await db.execute('ALTER TABLE transactions ADD COLUMN wallet_id INTEGER REFERENCES wallets(id)');
  await db.execute(
      'ALTER TABLE transactions ADD COLUMN target_wallet_id INTEGER REFERENCES wallets(id)');
  await db.execute('CREATE INDEX idx_tx_date ON transactions(date)');
  await db.execute('CREATE INDEX idx_tx_wallet ON transactions(wallet_id)');

  await db.execute('''
    CREATE TABLE budgets (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      category_id INTEGER REFERENCES categories(id) ON DELETE CASCADE,
      amount REAL NOT NULL,
      updated_at TEXT NOT NULL
    )
  ''');
  await db.execute(
      'CREATE UNIQUE INDEX idx_budget_category ON budgets(IFNULL(category_id, -1))');

  await db.execute('''
    CREATE TABLE recurring_transactions (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      type TEXT NOT NULL,
      amount REAL NOT NULL,
      category_id INTEGER NOT NULL REFERENCES categories(id),
      wallet_id INTEGER REFERENCES wallets(id),
      frequency TEXT NOT NULL,
      day_of_period INTEGER NOT NULL,
      start_date TEXT NOT NULL,
      next_date TEXT NOT NULL,
      auto_create INTEGER NOT NULL DEFAULT 0,
      is_active INTEGER NOT NULL DEFAULT 1,
      note TEXT,
      created_at TEXT NOT NULL
    )
  ''');

  await seedDefaultWallets(db);
  await mapTransactionsToWallets(db);
  await ensureTransferCategory(db);
}

/// v4: nợ hai chiều, tất toán sổ tiết kiệm và liên kết giao dịch với sổ/khoản vay.
/// Cột mới đều có DEFAULT/NULL nên dữ liệu cũ giữ nguyên (khoản vay cũ = 'lend').
Future<void> _migrateToV4(Database db) async {
  await db.execute("ALTER TABLE loans ADD COLUMN direction TEXT NOT NULL DEFAULT 'lend'");
  await db.execute('ALTER TABLE bank_deposits ADD COLUMN closed_date TEXT');
  await db.execute('ALTER TABLE bank_deposits ADD COLUMN actual_interest REAL');
  await db.execute('ALTER TABLE transactions ADD COLUMN ref_type TEXT');
  await db.execute('ALTER TABLE transactions ADD COLUMN ref_id INTEGER');
  await db.execute('CREATE INDEX idx_tx_ref ON transactions(ref_type, ref_id)');
}

/// v5: hàng đợi giao dịch chi tiêu gợi ý từ thông báo ngân hàng/ví.
Future<void> _migrateToV5(Database db) async {
  await db.execute('''
    CREATE TABLE pending_bank_transactions (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      package_name TEXT NOT NULL,
      bank_code TEXT,
      bank_name TEXT NOT NULL,
      raw_title TEXT,
      raw_body TEXT NOT NULL,
      amount REAL NOT NULL,
      type TEXT NOT NULL DEFAULT 'expense',
      suggested_category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL,
      suggested_wallet_id INTEGER REFERENCES wallets(id) ON DELETE SET NULL,
      suggested_note TEXT,
      tx_date TEXT NOT NULL,
      received_at TEXT NOT NULL,
      dedupe_hash TEXT NOT NULL UNIQUE,
      status TEXT NOT NULL DEFAULT 'pending',
      created_tx_id INTEGER REFERENCES transactions(id) ON DELETE SET NULL
    )
  ''');
  await db.execute(
      'CREATE INDEX idx_pending_bank_status ON pending_bank_transactions(status, received_at DESC)');
}

/// Seed 3 ví mặc định nếu chưa có ví nào. Dùng chung cho migration v3 và restore backup v2.
Future<void> seedDefaultWallets(DatabaseExecutor db) async {
  final existing = await db.rawQuery('SELECT COUNT(*) AS n FROM wallets');
  if (((existing.first['n'] as int?) ?? 0) > 0) return;
  final now = DateTime.now().toIso8601String();
  const wallets = [
    {'name': 'Tiền mặt', 'type': 'cash', 'icon': 'payments', 'color': '#2E7D32', 'is_default': 1},
    {'name': 'Tài khoản ngân hàng', 'type': 'bank', 'icon': 'account_balance', 'color': '#0277BD'},
    {'name': 'Thẻ tín dụng', 'type': 'credit', 'icon': 'credit_card', 'color': '#E65100'},
  ];
  for (var i = 0; i < wallets.length; i++) {
    await db.insert('wallets', {'is_default': 0, ...wallets[i], 'sort_order': i, 'created_at': now});
  }
}

/// Gán `wallet_id` cho giao dịch chưa có ví theo `payment_method`:
/// `qr` → TK ngân hàng, `credit` → Thẻ tín dụng, còn lại (cash/NULL/giá trị lạ) → Tiền mặt.
Future<void> mapTransactionsToWallets(DatabaseExecutor db) async {
  Future<int?> firstWallet(String type) async {
    final rows = await db.rawQuery(
        'SELECT id FROM wallets WHERE type = ? ORDER BY id LIMIT 1', [type]);
    return rows.isEmpty ? null : rows.first['id'] as int;
  }

  final cash = await firstWallet('cash');
  final bank = await firstWallet('bank');
  final credit = await firstWallet('credit');
  if (cash == null || bank == null || credit == null) return;
  await db.rawUpdate('''
    UPDATE transactions
    SET wallet_id = CASE payment_method WHEN 'qr' THEN ? WHEN 'credit' THEN ? ELSE ? END
    WHERE wallet_id IS NULL AND type IN ('income', 'expense')
  ''', [bank, credit, cash]);
}

/// Danh mục hệ thống "Chuyển tiền" (type `transfer`); trả về id.
Future<int> ensureTransferCategory(DatabaseExecutor db) async {
  final rows =
      await db.rawQuery("SELECT id FROM categories WHERE type = 'transfer' ORDER BY id LIMIT 1");
  if (rows.isNotEmpty) return rows.first['id'] as int;
  return db.insert('categories', {
    'name': 'Chuyển tiền',
    'type': 'transfer',
    'icon': 'swap_horiz',
    'color': '#607D8B',
    'is_default': 1,
  });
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

/// Chỉnh dữ liệu sau khi restore từ backup của phiên bản cũ hơn; các phiên bản schema
/// sau bổ sung vào đây.
class SchemaFixups {
  static Future<void> afterRestore(DatabaseExecutor db, int fromVersion) async {
    if (fromVersion < 3) {
      await seedDefaultWallets(db);
      await mapTransactionsToWallets(db);
      await ensureTransferCategory(db);
    }
  }
}
