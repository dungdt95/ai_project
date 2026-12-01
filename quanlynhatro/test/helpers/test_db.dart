import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Khởi tạo sqflite_common_ffi cho test.
void initFfi() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
}

/// Tạo thư mục tạm riêng cho mỗi test.
Directory makeTempDir() => Directory.systemTemp.createTempSync('qlnt_test_');

String dbPathIn(Directory dir, [String name = 'test.db']) =>
    p.join(dir.path, name);

/// Tạo DB schema v1 (trước khi có `locations` và `rooms.location_id`).
Future<void> createV1Schema(Database db) async {
  await db.execute('CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT)');
  await db.execute('''
    CREATE TABLE rooms (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      room_number TEXT NOT NULL,
      floor INTEGER,
      base_rent INTEGER NOT NULL,
      internet_fee INTEGER DEFAULT 0,
      elevator_fee INTEGER DEFAULT 0,
      washing_fee INTEGER DEFAULT 0,
      status TEXT DEFAULT 'occupied',
      notes TEXT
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
      FOREIGN KEY (room_id) REFERENCES rooms (id),
      FOREIGN KEY (tenant_id) REFERENCES tenants (id)
    )
  ''');
  await db.execute(
      'CREATE INDEX idx_invoice_room_month ON invoices(room_id, year, month)');
}

/// Dữ liệu mẫu cho DB v1.
Future<void> seedV1(Database db, {String bankName = 'acb'}) async {
  await db.insert('settings', {'key': 'building_name', 'value': 'Nhà Test'});
  await db.insert('settings', {'key': 'bank_name', 'value': bankName});
  await db.insert('settings', {'key': 'bank_account', 'value': '123456'});
  await db.insert('settings', {'key': 'elec_price', 'value': '4000'});
  await db.insert('rooms', {
    'room_number': '101',
    'floor': 1,
    'base_rent': 2000000,
    'internet_fee': 100000,
  });
  await db.insert('tenants',
      {'room_id': 1, 'full_name': 'Nguyễn Văn A', 'deposit': 2000000});
  await db.insert('invoices', {
    'room_id': 1,
    'tenant_id': 1,
    'month': 11,
    'year': 2026,
    'rent_fee': 2000000,
    'elec_old': 10,
    'elec_new': 60,
    'elec_unit_price': 4000,
    'is_paid': 1,
    'paid_date': '2026-11-05T00:00:00.000',
    'created_at': '2026-11-01T00:00:00.000',
  });
}

/// Tạo DB v1 ở [path] rồi đóng lại (user_version = 1).
Future<void> buildV1File(String path, {String bankName = 'acb'}) async {
  final db = await databaseFactory.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, v) async {
        await createV1Schema(db);
        await seedV1(db, bankName: bankName);
      },
    ),
  );
  await db.close();
}

/// Đọc schema dạng tập hợp: bảng -> {cột -> "kiểu|notnull|default|pk"}.
Future<Map<String, Map<String, String>>> readSchema(Database db) async {
  final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'");
  final result = <String, Map<String, String>>{};
  for (final t in tables) {
    final name = t['name'] as String;
    final cols = await db.rawQuery('PRAGMA table_info($name)');
    result[name] = {
      for (final c in cols)
        c['name'] as String:
            '${c['type']}|${c['notnull']}|${c['dflt_value']}|${c['pk']}',
    };
  }
  return result;
}

Future<Set<String>> readIndexNames(Database db) async {
  final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='index' AND name NOT LIKE 'sqlite_%'");
  return rows.map((r) => r['name'] as String).toSet();
}
