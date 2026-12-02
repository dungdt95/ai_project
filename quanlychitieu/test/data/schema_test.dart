import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/data/database/schema.dart' as schema;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../helpers/seed.dart';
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

  group('DB v3', () {
    test('cài mới dựng đủ schema v3: bảng, cột, index, seed ví và danh mục transfer', () async {
      expect(schema.kDatabaseVersion, greaterThanOrEqualTo(3));
      final tables = (await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'"))
          .map((r) => r['name'])
          .toSet();
      expect(tables, containsAll(['wallets', 'budgets', 'recurring_transactions']));
      final cols = (await db.rawQuery('PRAGMA table_info(transactions)')).map((r) => r['name']);
      expect(cols, containsAll(['wallet_id', 'target_wallet_id']));
      final idx = (await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'index'"))
          .map((r) => r['name'])
          .toSet();
      expect(idx, containsAll(['idx_tx_date', 'idx_tx_wallet', 'idx_budget_category']));

      final wallets = await db.query('wallets', orderBy: 'id');
      expect(wallets.map((w) => w['type']), ['cash', 'bank', 'credit']);
      expect(wallets.map((w) => w['name']), ['Tiền mặt', 'Tài khoản ngân hàng', 'Thẻ tín dụng']);
      expect(wallets.where((w) => w['is_default'] == 1), hasLength(1));
      expect(wallets.first['is_default'], 1);
      final transfer = await db.query('categories', where: "type = 'transfer'");
      expect(transfer, hasLength(1));
      expect(transfer.single['name'], 'Chuyển tiền');
      expect(transfer.single['icon'], 'swap_horiz');
    });

    test('ngân sách: mỗi danh mục một dòng, chỉ một dòng "tổng" (category_id NULL)', () async {
      final cat = await categoryId(db, 'Ăn uống', 'expense');
      Future<void> add(int? c) =>
          db.insert('budgets', {'category_id': c, 'amount': 1.0, 'updated_at': 'x'});
      await add(cat);
      await add(null);
      expect(() => add(cat), throwsA(isA<DatabaseException>()));
      expect(() => add(null), throwsA(isA<DatabaseException>()));
    });

    test('nâng cấp v2 → v3 giữ giao dịch và map ví theo payment_method', () async {
      final dir = Directory.systemTemp.createTempSync('qlct_mig');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/m.db';

      final v2 = await databaseFactory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 2,
          onConfigure: schema.onConfigure,
          onCreate: (d, _) => schema.onCreate(d, 2),
        ),
      );
      final food = await categoryId(v2, 'Ăn uống', 'expense');
      Future<int> add(String? method, double amount, {String type = 'expense'}) =>
          v2.insert('transactions', {
            'type': type, 'amount': amount, 'category_id': food, 'date': '2026-05-01',
            'note': 'n$amount', 'payment_method': method,
            'created_at': 'c', 'updated_at': 'u',
          });
      final cashId = await add('cash', 1);
      final qrId = await add('qr', 2);
      final creditId = await add('credit', 3);
      final nullId = await add(null, 4);
      final weirdId = await add('momo', 5);
      final incomeQr = await add('qr', 6, type: 'income');
      expect(await _count(v2, 'categories', "WHERE type = 'transfer'"), 0);
      await v2.close();

      final v3 = await databaseFactory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 3,
          onConfigure: schema.onConfigure,
          onUpgrade: schema.onUpgrade,
        ),
      );
      addTearDown(v3.close);

      final cash = await walletOfType(v3, 'cash');
      final bank = await walletOfType(v3, 'bank');
      final credit = await walletOfType(v3, 'credit');
      final walletOf = {
        for (final r in await v3.query('transactions')) r['id']: r['wallet_id'],
      };
      expect(walletOf, {
        cashId: cash, qrId: bank, creditId: credit, nullId: cash, weirdId: cash, incomeQr: bank,
      });
      // Dữ liệu cũ còn nguyên.
      final rows = await v3.query('transactions', orderBy: 'id');
      expect(rows.map((r) => r['amount']), [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]);
      expect(rows.map((r) => r['note']), ['n1.0', 'n2.0', 'n3.0', 'n4.0', 'n5.0', 'n6.0']);
      expect(rows.map((r) => r['payment_method']), ['cash', 'qr', 'credit', null, 'momo', 'qr']);
      expect(rows.every((r) => r['target_wallet_id'] == null), isTrue);

      expect(await _count(v3, 'wallets'), 3);
      expect(
          (await v3.query('wallets', where: 'is_default = 1')).single['id'], cash);
      expect(await _count(v3, 'categories', "WHERE type = 'transfer'"), 1);
      expect(await _count(v3, 'budgets'), 0);
      expect(await _count(v3, 'recurring_transactions'), 0);
      expect(await v3.getVersion(), 3);
    });
  });
}
