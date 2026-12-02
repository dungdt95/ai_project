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
      expect(await _count(db, 'categories'), 13);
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
    expect(await _count(db, 'categories'), 13);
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
}
