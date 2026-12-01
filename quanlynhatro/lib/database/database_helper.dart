import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter/foundation.dart';

import '../utils/meter_label.dart';
import '../utils/vietqr_utils.dart';

class DatabaseHelper {
  DatabaseHelper._();
  static final DatabaseHelper instance = DatabaseHelper._();
  static Database? _db;

  static const String dbName = 'quanlynhatro.db';
  static const int dbVersion = 7;

  Future<Database> get db async {
    _db ??= await _open();
    return _db!;
  }

  Future<Database> _open() async {
    if (_isDesktop) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    final dir = await getApplicationDocumentsDirectory();
    final path = p.join(dir.path, dbName);
    return openDatabase(
      path,
      version: dbVersion,
      onCreate: onCreateSchema,
      onUpgrade: onUpgradeSchema,
    );
  }

  /// Callback onCreate dùng chung cho app và test.
  @visibleForTesting
  static Future<void> onCreateSchema(Database db, int version) =>
      _createSchema(db);

  /// Callback onUpgrade: chuỗi `if` tuần tự, không dùng else.
  @visibleForTesting
  static Future<void> onUpgradeSchema(
      Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2 && newVersion >= 2) await _upgradeV1toV2(db);
    if (oldVersion < 3 && newVersion >= 3) await _upgradeV2toV3(db);
    if (oldVersion < 4 && newVersion >= 4) await _upgradeV3toV4(db);
    if (oldVersion < 5 && newVersion >= 5) await _upgradeV4toV5(db);
    if (oldVersion < 6 && newVersion >= 6) await _upgradeV5toV6(db);
    if (oldVersion < 7 && newVersion >= 7) await _upgradeV6toV7(db);
  }

  /// Mở DB bằng factory/đường dẫn tùy ý (test dùng sqflite_common_ffi).
  @visibleForTesting
  static Future<Database> openWithFactory(
    DatabaseFactory factory,
    String path, {
    int version = dbVersion,
  }) {
    return factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: version,
        onCreate: onCreateSchema,
        onUpgrade: onUpgradeSchema,
      ),
    );
  }

  /// Gán DB đã mở sẵn (test) để các repository dùng chung.
  @visibleForTesting
  void setDatabaseForTest(Database? database) {
    _db = database;
  }

  bool get _isDesktop {
    if (kIsWeb) return false;
    return Platform.isWindows || Platform.isLinux || Platform.isMacOS;
  }

  Future<String> getDbPath() async {
    final dir = await getApplicationDocumentsDirectory();
    return p.join(dir.path, dbName);
  }

  static Future<void> _createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE locations (
        id               INTEGER PRIMARY KEY AUTOINCREMENT,
        name             TEXT NOT NULL,
        address          TEXT,
        owner_name       TEXT,
        owner_phone      TEXT,
        bank_name        TEXT,
        bank_account     TEXT,
        bank_holder      TEXT,
        transfer_template TEXT,
        elec_price       INTEGER DEFAULT 3500,
        water_price      INTEGER DEFAULT 32000,
        invoice_footer   TEXT,
        qr_image_path    TEXT,
        sort_order       INTEGER DEFAULT 0,
        created_at       TEXT,
        bank_bin         TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE rooms (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        location_id INTEGER NOT NULL DEFAULT 1,
        room_number TEXT NOT NULL,
        floor INTEGER,
        base_rent INTEGER NOT NULL,
        internet_fee INTEGER DEFAULT 0,
        elevator_fee INTEGER DEFAULT 0,
        washing_fee INTEGER DEFAULT 0,
        status TEXT DEFAULT 'occupied',
        notes TEXT,
        meter_label TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE tenants (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        room_id INTEGER NOT NULL,
        full_name TEXT NOT NULL,
        phone TEXT,
        id_card TEXT,
        contract_start TEXT,
        contract_end TEXT,
        deposit INTEGER DEFAULT 0,
        is_current INTEGER DEFAULT 1,
        notes TEXT,
        id_front_path TEXT,
        id_back_path TEXT,
        contract_image_path TEXT,
        move_out_date TEXT,
        birth_date TEXT,
        permanent_address TEXT,
        FOREIGN KEY (room_id) REFERENCES rooms (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE invoices (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        room_id INTEGER NOT NULL,
        tenant_id INTEGER,
        month INTEGER NOT NULL,
        year INTEGER NOT NULL,
        rent_fee INTEGER DEFAULT 0,
        internet_fee INTEGER DEFAULT 0,
        elevator_fee INTEGER DEFAULT 0,
        washing_fee INTEGER DEFAULT 0,
        elec_old INTEGER DEFAULT 0,
        elec_new INTEGER DEFAULT 0,
        elec_unit_price INTEGER DEFAULT 3500,
        water_old INTEGER DEFAULT 0,
        water_new INTEGER DEFAULT 0,
        water_unit_price INTEGER DEFAULT 32000,
        is_paid INTEGER DEFAULT 0,
        paid_date TEXT,
        created_at TEXT,
        extra_fee INTEGER DEFAULT 0,
        extra_fee_note TEXT,
        notes TEXT,
        elec_image_path TEXT,
        water_image_path TEXT,
        prev_debt INTEGER DEFAULT 0,
        debt_carried_to INTEGER,
        FOREIGN KEY (room_id) REFERENCES rooms (id),
        FOREIGN KEY (tenant_id) REFERENCES tenants (id)
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_invoice_room_month ON invoices(room_id, year, month)',
    );

    await _createV5Tables(db);
    await _createV7Tables(db);
  }

  /// Các bảng mới của v5 (dùng chung cho cài mới và migration).
  static Future<void> _createV5Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS expenses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        location_id INTEGER NOT NULL,
        month INTEGER NOT NULL,
        year INTEGER NOT NULL,
        category TEXT NOT NULL,
        title TEXT NOT NULL,
        amount INTEGER NOT NULL,
        meter_used INTEGER,
        expense_date TEXT,
        receipt_image_path TEXT,
        notes TEXT,
        created_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoice_id INTEGER NOT NULL,
        amount INTEGER NOT NULL,
        paid_at TEXT NOT NULL,
        method TEXT DEFAULT 'transfer',
        note TEXT,
        FOREIGN KEY (invoice_id) REFERENCES invoices (id)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS room_members (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        tenant_id INTEGER NOT NULL,
        full_name TEXT NOT NULL,
        phone TEXT,
        id_card TEXT,
        id_front_path TEXT,
        id_back_path TEXT,
        notes TEXT,
        FOREIGN KEY (tenant_id) REFERENCES tenants (id)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_payment_invoice ON payments(invoice_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_expense_loc_month '
      'ON expenses(location_id, year, month)',
    );
  }

  /// Các bảng mới của v7 (dùng chung cho cài mới và migration).
  static Future<void> _createV7Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS room_assets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        room_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        quantity INTEGER DEFAULT 1,
        condition TEXT DEFAULT 'good',
        notes TEXT,
        FOREIGN KEY (room_id) REFERENCES rooms (id)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS maintenance_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        room_id INTEGER NOT NULL,
        title TEXT NOT NULL,
        description TEXT,
        status TEXT DEFAULT 'open',
        cost INTEGER DEFAULT 0,
        reported_at TEXT,
        resolved_at TEXT,
        expense_id INTEGER,
        FOREIGN KEY (room_id) REFERENCES rooms (id)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_asset_room ON room_assets(room_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_maint_room ON maintenance_logs(room_id)',
    );
  }

  static Future<void> _upgradeV1toV2(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS locations (
        id               INTEGER PRIMARY KEY AUTOINCREMENT,
        name             TEXT NOT NULL,
        address          TEXT,
        owner_name       TEXT,
        owner_phone      TEXT,
        bank_name        TEXT,
        bank_account     TEXT,
        bank_holder      TEXT,
        transfer_template TEXT,
        elec_price       INTEGER DEFAULT 3500,
        water_price      INTEGER DEFAULT 32000,
        invoice_footer   TEXT,
        qr_image_path    TEXT,
        sort_order       INTEGER DEFAULT 0,
        created_at       TEXT
      )
    ''');

    // Đọc settings hiện tại để tạo location mặc định
    final settingsRows = await db.query('settings');
    final s = {for (final r in settingsRows) r['key'] as String: r['value'] as String?};

    await db.insert('locations', {
      'name': s['building_name'] ?? 'Nhà trọ',
      'address': s['building_address'],
      'owner_name': s['owner_name'],
      'owner_phone': s['owner_phone'],
      'bank_name': s['bank_name'],
      'bank_account': s['bank_account'],
      'bank_holder': s['bank_holder'],
      'transfer_template': s['transfer_template'],
      'elec_price': int.tryParse(s['elec_price'] ?? '') ?? 3500,
      'water_price': int.tryParse(s['water_price'] ?? '') ?? 32000,
      'invoice_footer': s['invoice_footer'],
      'sort_order': 0,
      'created_at': DateTime.now().toIso8601String(),
    });

    // Thêm cột location_id vào rooms; phòng cũ tự nhận location id=1
    await db.execute(
      'ALTER TABLE rooms ADD COLUMN location_id INTEGER NOT NULL DEFAULT 1',
    );
  }

  static Future<void> _upgradeV2toV3(Database db) async {
    await db.execute('ALTER TABLE locations ADD COLUMN bank_bin TEXT');
    await db.execute(
        'ALTER TABLE invoices ADD COLUMN extra_fee INTEGER DEFAULT 0');
    await db.execute('ALTER TABLE invoices ADD COLUMN extra_fee_note TEXT');
    await db.execute('ALTER TABLE invoices ADD COLUMN notes TEXT');

    // Điền bank_bin theo bank_name (không phân biệt hoa thường/dấu)
    final locs = await db.query('locations', columns: ['id', 'bank_name']);
    for (final l in locs) {
      final bank = findBankByName(l['bank_name'] as String?);
      if (bank == null) continue;
      await db.update('locations', {'bank_bin': bank.bin},
          where: 'id = ?', whereArgs: [l['id']]);
    }
  }

  static Future<void> _upgradeV3toV4(Database db) async {
    await db.execute('ALTER TABLE invoices ADD COLUMN elec_image_path TEXT');
    await db.execute('ALTER TABLE invoices ADD COLUMN water_image_path TEXT');
    await db.execute('ALTER TABLE rooms ADD COLUMN meter_label TEXT');

    // Gợi ý nhãn công tơ theo số phòng (chủ nhà sẽ sửa tay nếu khác).
    final rooms = await db.query('rooms', columns: ['id', 'room_number']);
    for (final r in rooms) {
      final label = suggestMeterLabel(r['room_number'] as String?);
      if (label == null) continue;
      await db.update('rooms', {'meter_label': label},
          where: 'id = ?', whereArgs: [r['id']]);
    }
  }

  /// v5: thu nhiều lần (payments), kết chuyển nợ, thu–chi, người ở cùng,
  /// ảnh giấy tờ + ngày trả phòng của khách.
  static Future<void> _upgradeV4toV5(Database db) async {
    await db.execute(
        'ALTER TABLE invoices ADD COLUMN prev_debt INTEGER DEFAULT 0');
    await db.execute('ALTER TABLE invoices ADD COLUMN debt_carried_to INTEGER');
    await db.execute('ALTER TABLE tenants ADD COLUMN id_front_path TEXT');
    await db.execute('ALTER TABLE tenants ADD COLUMN id_back_path TEXT');
    await db.execute('ALTER TABLE tenants ADD COLUMN contract_image_path TEXT');
    await db.execute('ALTER TABLE tenants ADD COLUMN move_out_date TEXT');
    await _createV5Tables(db);

    // HĐ đã thu (is_paid=1) -> 1 payment bằng đúng Invoice.total (tính lại
    // bằng SQL vì total không lưu; khớp getter: số dùng không âm, tối đa
    // 999999, đơn giá NULL -> mặc định, có extra_fee).
    await db.execute('''
      INSERT INTO payments (invoice_id, amount, paid_at, method)
      SELECT id,
        COALESCE(rent_fee,0) + COALESCE(internet_fee,0)
        + COALESCE(elevator_fee,0) + COALESCE(washing_fee,0)
        + COALESCE(extra_fee,0)
        + MIN(MAX(COALESCE(elec_new,0) - COALESCE(elec_old,0), 0), 999999)
          * COALESCE(elec_unit_price, 3500)
        + MIN(MAX(COALESCE(water_new,0) - COALESCE(water_old,0), 0), 999999)
          * COALESCE(water_unit_price, 32000),
        COALESCE(paid_date, created_at, strftime('%Y-%m-%dT%H:%M:%f','now')),
        'transfer'
      FROM invoices WHERE is_paid = 1
    ''');
  }

  /// v6: thông tin đọc từ CCCD (ngày sinh, hộ khẩu thường trú) của khách.
  static Future<void> _upgradeV5toV6(Database db) async {
    await db.execute('ALTER TABLE tenants ADD COLUMN birth_date TEXT');
    await db.execute('ALTER TABLE tenants ADD COLUMN permanent_address TEXT');
  }

  /// v7: tài sản bàn giao + nhật ký bảo trì của phòng.
  static Future<void> _upgradeV6toV7(Database db) => _createV7Tables(db);

  Future<void> resetDatabase() async {
    final database = await db;
    await database.close();
    _db = null;
    final path = await getDbPath();
    final f = File(path);
    if (await f.exists()) await f.delete();
  }

  /// Đóng kết nối DB (để có thể ghi đè file khi khôi phục backup).
  Future<void> closeDb() async {
    if (_db != null) {
      await _db!.close();
      _db = null;
    }
  }
}
