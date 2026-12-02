import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/data/database/schema.dart' as schema;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../helpers/test_db.dart';

Future<int> _count(Database db, String table, [String? where]) async {
  final r = await db.rawQuery('SELECT COUNT(*) AS n FROM $table ${where ?? ''}');
  return r.first['n'] as int;
}

void main() {
  late Database db;

  setUp(() async => db = await openTestDb());
  tearDown(() => db.close());

  test('onCreate dựng đủ bảng và bật foreign_keys', () async {
    final tables = (await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'"))
        .map((r) => r['name'])
        .toSet();
    expect(
      tables,
      containsAll([
        'categories', 'transactions', 'banks', 'bank_deposits', 'borrowers',
        'loans', 'loan_payments', 'settings', 'calendar_notes',
      ]),
    );
    expect((await db.rawQuery('PRAGMA foreign_keys')).first['foreign_keys'], 1);
    expect(await db.getVersion(), schema.kDatabaseVersion);
  });

  test('seed đủ danh mục, ngân hàng, settings', () async {
    expect(await _count(db, 'categories', "WHERE type = 'expense'"), 8);
    expect(await _count(db, 'categories', "WHERE type = 'income'"), 5);
    expect(await _count(db, 'banks'), 3);
    final settings = {
      for (final r in await db.query('settings')) r['key']: r['value'],
    };
    expect(settings['due_reminder_days'], '3');
    expect(settings['pin_enabled'], 'false');
    expect(settings['theme'], 'light');
  });

  test('khóa ngoại được thực thi (giao dịch không có danh mục bị từ chối)', () async {
    expect(
      () => db.insert('transactions', {
        'type': 'expense', 'amount': 1, 'category_id': 9999, 'date': '2026-01-01',
        'created_at': 'x', 'updated_at': 'x',
      }),
      throwsA(isA<DatabaseException>()),
    );
  });

  test('migration v1 → v2 giữ dữ liệu và thêm calendar_notes', () async {
    final old = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        singleInstance: false,
        onConfigure: schema.onConfigure,
        onCreate: (d, _) => schema.onCreate(d, 1),
      ),
    );
    addTearDown(old.close);
    expect((await old.rawQuery("SELECT name FROM sqlite_master WHERE name = 'calendar_notes'")), isEmpty);

    final catId = (await old.query('categories', limit: 1)).first['id'];
    await old.insert('transactions', {
      'type': 'expense', 'amount': 123000.0, 'category_id': catId, 'date': '2026-05-01',
      'created_at': 'x', 'updated_at': 'x',
    });

    await schema.onUpgrade(old, 1, 2);

    expect(await _count(old, 'transactions'), 1);
    expect((await old.query('transactions')).first['amount'], 123000.0);
    await old.insert('calendar_notes', {
      'date': '2026-05-01', 'title': 't', 'created_at': 'x', 'updated_at': 'x',
    });
    expect(await _count(old, 'calendar_notes'), 1);
    final idx = await old.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index' AND name = 'idx_calendar_notes_date'");
    expect(idx, isNotEmpty);
  });
}
