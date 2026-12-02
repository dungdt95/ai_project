import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/data/database/schema.dart';
import 'package:quanlychitieu/services/backup_restore.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../helpers/seed.dart';
import '../helpers/test_db.dart';

Future<int> _count(Database db, String table) async =>
    (await db.rawQuery('SELECT COUNT(*) AS n FROM $table')).first['n'] as int;

void main() {
  late Database db;

  setUp(() async => db = await openTestDb());
  tearDown(() => db.close());

  Future<void> addSampleData() async {
    await addTx(db, type: 'expense', amount: 111, date: '2026-05-01', note: 'giữ lại');
    final b = await addBorrower(db);
    final loan = await addLoan(db, borrowerId: b, amount: 1000);
    await addPayment(db, loan, 100);
    await addDeposit(db, amount: 5000);
  }

  test('export có schema_version và exported_at', () async {
    final backup = await BackupRestore.buildBackup(db);
    expect(backup['schema_version'], kDatabaseVersion);
    expect(DateTime.tryParse(backup['exported_at'] as String), isNotNull);
    for (final t in BackupRestore.tables) {
      expect(backup[t], isA<List>());
    }
  });

  test('xuất rồi khôi phục vào DB khác cho ra cùng dữ liệu', () async {
    await addSampleData();
    final json = jsonEncode(await BackupRestore.buildBackup(db));

    final other = await openTestDb();
    addTearDown(other.close);
    final result = await BackupRestore.restoreFromJson(other, json);
    expect(result.success, isTrue);
    for (final t in BackupRestore.tables) {
      expect(await _count(other, t), await _count(db, t), reason: t);
    }
    expect((await other.query('transactions')).first['note'], 'giữ lại');
  });

  group('file sai định dạng → báo lỗi và KHÔNG xóa dữ liệu', () {
    Future<void> expectRejected(String content) async {
      await addSampleData();
      final before = await _count(db, 'transactions');
      final result = await BackupRestore.restoreFromJson(db, content);
      expect(result.success, isFalse);
      expect(result.message, isNotEmpty);
      expect(await _count(db, 'transactions'), before);
      expect(await _count(db, 'categories'), 14);
      expect(await _count(db, 'loans'), 1);
    }

    test('không phải JSON', () => expectRejected('xin chào'));
    test('JSON nhưng không phải object', () => expectRejected('[1,2,3]'));
    test('thiếu bảng categories', () => expectRejected('{"transactions": []}'));
    test('thiếu bảng transactions', () => expectRejected('{"categories": []}'));
    test('bảng không phải danh sách', () => expectRejected('{"categories": {}, "transactions": []}'));
    test('hàng không phải object', () =>
        expectRejected('{"categories": [], "transactions": [], "loans": [1]}'));
    test('schema_version sai kiểu', () =>
        expectRejected('{"schema_version": "2", "categories": [], "transactions": []}'));
  });

  test('backup từ phiên bản cao hơn bị từ chối, dữ liệu còn nguyên', () async {
    await addSampleData();
    final content = jsonEncode({
      'schema_version': kDatabaseVersion + 1,
      'categories': [],
      'transactions': [],
    });
    final result = await BackupRestore.restoreFromJson(db, content);
    expect(result.success, isFalse);
    expect(result.message, contains('mới hơn'));
    expect(await _count(db, 'transactions'), 1);
  });

  test('dữ liệu vi phạm khóa ngoại → rollback, dữ liệu cũ còn nguyên', () async {
    await addSampleData();
    final content = jsonEncode({
      'schema_version': kDatabaseVersion,
      'categories': [
        {'id': 1, 'name': 'A', 'type': 'expense'},
      ],
      'transactions': [
        // category_id 99 không tồn tại.
        {'id': 1, 'type': 'expense', 'amount': 5, 'category_id': 99, 'date': '2026-01-01',
         'created_at': 'x', 'updated_at': 'x'},
      ],
    });
    final result = await BackupRestore.restoreFromJson(db, content);
    expect(result.success, isFalse);
    expect(await _count(db, 'transactions'), 1);
    expect(await _count(db, 'categories'), 14);
    expect((await db.query('transactions')).first['note'], 'giữ lại');
  });

  test('cột lạ trong file bị bỏ qua', () async {
    final content = jsonEncode({
      'schema_version': kDatabaseVersion,
      'categories': [
        {'id': 1, 'name': 'Ăn', 'type': 'expense', 'cot_la': 'x', 'wallet_id': 7},
      ],
      'transactions': [
        {'id': 1, 'type': 'expense', 'amount': 5, 'category_id': 1, 'date': '2026-01-01',
         'created_at': 'x', 'updated_at': 'x', 'ref_type': 'deposit_open'},
      ],
    });
    final result = await BackupRestore.restoreFromJson(db, content);
    expect(result.success, isTrue, reason: result.message);
    expect(await _count(db, 'categories'), 1);
    expect((await db.query('transactions')).single['amount'], 5);
  });

  test('backup cũ không có schema_version (v2) và thiếu bảng → khôi phục được, bảng thiếu để trống', () async {
    await addSampleData();
    final content = jsonEncode({
      'categories': [
        {'id': 1, 'name': 'Ăn', 'type': 'expense', 'is_default': 1},
      ],
      'transactions': [
        {'id': 1, 'type': 'expense', 'amount': 9, 'category_id': 1, 'date': '2026-01-01',
         'created_at': 'x', 'updated_at': 'x'},
      ],
    });
    final result = await BackupRestore.restoreFromJson(db, content);
    expect(result.success, isTrue, reason: result.message);
    expect(await _count(db, 'transactions'), 1);
    expect(await _count(db, 'loans'), 0);
    expect(await _count(db, 'bank_deposits'), 0);
    expect(await _count(db, 'calendar_notes'), 0);
  });

  test('settings (gồm theme) được khôi phục từ file', () async {
    final content = jsonEncode({
      'schema_version': kDatabaseVersion,
      'categories': [],
      'transactions': [],
      'settings': [
        {'key': 'theme_color', 'value': 'teal'},
        {'key': 'theme_mode', 'value': 'dark'},
      ],
    });
    expect((await BackupRestore.restoreFromJson(db, content)).success, isTrue);
    final rows = {for (final r in await db.query('settings')) r['key']: r['value']};
    expect(rows, {'theme_color': 'teal', 'theme_mode': 'dark'});
  });

  test('tables có ví, ngân sách, định kỳ và ví nằm trước giao dịch (đúng thứ tự khóa ngoại)', () {
    expect(BackupRestore.tables, containsAll(['wallets', 'budgets', 'recurring_transactions']));
    expect(BackupRestore.tables.indexOf('wallets'),
        lessThan(BackupRestore.tables.indexOf('transactions')));
    expect(BackupRestore.tables.indexOf('categories'),
        lessThan(BackupRestore.tables.indexOf('budgets')));
    expect(BackupRestore.tables.indexOf('wallets'),
        lessThan(BackupRestore.tables.indexOf('recurring_transactions')));
  });

  test('backup v2 (không có schema_version) khôi phục vào DB v3 → seed ví và map giao dịch', () async {
    Map<String, Object?> tx(int id, String? method) => {
          'id': id, 'type': 'expense', 'amount': 10.0 * id, 'category_id': 1,
          'date': '2026-01-01', 'payment_method': method,
          'created_at': 'x', 'updated_at': 'x',
        };
    final content = jsonEncode({
      'categories': [
        {'id': 1, 'name': 'Ăn', 'type': 'expense', 'is_default': 1},
      ],
      'transactions': [tx(1, 'cash'), tx(2, 'qr'), tx(3, 'credit'), tx(4, null), tx(5, 'la')],
    });
    final result = await BackupRestore.restoreFromJson(db, content);
    expect(result.success, isTrue, reason: result.message);

    final wallets = await db.query('wallets', orderBy: 'id');
    expect(wallets.map((w) => w['type']), ['cash', 'bank', 'credit']);
    expect(wallets.where((w) => w['is_default'] == 1).single['type'], 'cash');
    final cash = await walletOfType(db, 'cash');
    final bank = await walletOfType(db, 'bank');
    final credit = await walletOfType(db, 'credit');
    final byId = {
      for (final r in await db.query('transactions')) r['id']: r['wallet_id'],
    };
    expect(byId, {1: cash, 2: bank, 3: credit, 4: cash, 5: cash});
    expect(await _count(db, 'categories'), 2); // Ăn + Chuyển tiền
    expect(
        await db.query('categories', where: "type = 'transfer'"), hasLength(1));
  });

  test('backup v3 giữ nguyên ví, ngân sách, định kỳ và wallet_id khi khôi phục', () async {
    final bank = await walletOfType(db, 'bank');
    final credit = await walletOfType(db, 'credit');
    final food = await categoryId(db, 'Ăn uống', 'expense');
    await db.update('wallets', {'name': 'VCB', 'credit_limit': 1.0}, where: 'id = ?', whereArgs: [bank]);
    await addTx(db, type: 'expense', amount: 5, date: '2026-05-01', walletId: credit);
    await db.insert('budgets', {'category_id': food, 'amount': 1000.0, 'updated_at': 'x'});
    await db.insert('budgets', {'amount': 5000.0, 'updated_at': 'x'});
    await db.insert('recurring_transactions', {
      'type': 'expense', 'amount': 1.0, 'category_id': food, 'wallet_id': bank,
      'frequency': 'monthly', 'day_of_period': 5, 'start_date': '2026-01-05',
      'next_date': '2026-06-05', 'created_at': 'x',
    });
    final json = jsonEncode(await BackupRestore.buildBackup(db));

    final other = await openTestDb();
    addTearDown(other.close);
    final result = await BackupRestore.restoreFromJson(other, json);
    expect(result.success, isTrue, reason: result.message);
    expect((await other.query('wallets', where: 'id = ?', whereArgs: [bank])).single['name'], 'VCB');
    expect((await other.query('transactions')).single['wallet_id'], credit);
    expect(await _count(other, 'wallets'), 3);
    expect(await _count(other, 'budgets'), 2);
    expect(await _count(other, 'recurring_transactions'), 1);
    expect(await _count(other, 'categories'), 14); // không seed thêm danh mục transfer
  });
}
