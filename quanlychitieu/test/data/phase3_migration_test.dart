import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/data/database/schema.dart' as schema;
import 'package:quanlychitieu/services/backup_restore.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../helpers/seed.dart';
import '../helpers/test_db.dart';

Future<Set<String>> _columns(Database db, String table) async =>
    (await db.rawQuery('PRAGMA table_info($table)')).map((r) => r['name'] as String).toSet();

void main() {
  setUpAll(initFfi);

  test('cài mới có version >= 4 và cột/chỉ mục v4', () async {
    final db = await openTestDb();
    addTearDown(db.close);
    expect(schema.kDatabaseVersion, greaterThanOrEqualTo(4));
    expect(await db.getVersion(), schema.kDatabaseVersion);
    expect(await _columns(db, 'loans'), contains('direction'));
    expect(await _columns(db, 'bank_deposits'), containsAll(['closed_date', 'actual_interest']));
    expect(await _columns(db, 'transactions'), containsAll(['ref_type', 'ref_id']));
    final idx = (await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'index'"))
        .map((r) => r['name']);
    expect(idx, contains('idx_tx_ref'));
  });

  test('nâng cấp v3 → v4 giữ dữ liệu, khoản vay cũ là lend, cột mới NULL', () async {
    final dir = Directory.systemTemp.createTempSync('qlct_mig4');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/m.db';

    final v3 = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 3,
        onConfigure: schema.onConfigure,
        onCreate: (d, _) => schema.onCreate(d, 3),
      ),
    );
    final cash = await walletOfType(v3, 'cash');
    final txId =
        await addTx(v3, type: 'expense', amount: 777, date: '2026-05-01', note: 'cũ', walletId: cash);
    final b = await addBorrower(v3, 'Bình');
    final loanId = await addLoan(v3, borrowerId: b, amount: 5000000, status: 'partial');
    await addPayment(v3, loanId, 1000000);
    final depId = await addDeposit(v3, amount: 20000000);
    expect(await _columns(v3, 'loans'), isNot(contains('direction')));
    await v3.close();

    final v4 = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 4,
        onConfigure: schema.onConfigure,
        onUpgrade: schema.onUpgrade,
      ),
    );
    addTearDown(v4.close);

    expect(await v4.getVersion(), 4);
    final tx = (await v4.query('transactions', where: 'id = ?', whereArgs: [txId])).single;
    expect(tx['amount'], 777.0);
    expect(tx['note'], 'cũ');
    expect(tx['wallet_id'], cash);
    expect(tx['ref_type'], isNull);
    expect(tx['ref_id'], isNull);

    final loan = (await v4.query('loans', where: 'id = ?', whereArgs: [loanId])).single;
    expect(loan['direction'], 'lend');
    expect(loan['amount'], 5000000.0);
    expect(loan['status'], 'partial');
    expect((await v4.query('loan_payments')).single['amount'], 1000000.0);

    final dep = (await v4.query('bank_deposits', where: 'id = ?', whereArgs: [depId])).single;
    expect(dep['amount'], 20000000.0);
    expect(dep['status'], 'active');
    expect(dep['closed_date'], isNull);
    expect(dep['actual_interest'], isNull);

    // Có thể ghi giá trị mới vào cột v4.
    await v4.update('loans', {'direction': 'borrow'}, where: 'id = ?', whereArgs: [loanId]);
    expect((await v4.query('loans')).single['direction'], 'borrow');
  });

  group('backup', () {
    test('v4 xuất rồi khôi phục: giữ direction, ref_type, ref_id, closed_date, actual_interest',
        () async {
      final db = await openTestDb();
      addTearDown(db.close);
      final cash = await walletOfType(db, 'cash');
      final b = await addBorrower(db);
      final loan = await addLoan(db, borrowerId: b, amount: 100);
      await db.update('loans', {'direction': 'borrow'}, where: 'id = ?', whereArgs: [loan]);
      final dep = await addDeposit(db, amount: 500, status: 'closed');
      await db.update('bank_deposits', {'closed_date': '2026-06-01', 'actual_interest': 12.5},
          where: 'id = ?', whereArgs: [dep]);
      final txId =
          await addTx(db, type: 'transfer', amount: 500, date: '2026-01-01', walletId: cash);
      await db.update('transactions', {'ref_type': 'deposit_open', 'ref_id': dep},
          where: 'id = ?', whereArgs: [txId]);

      final backup = await BackupRestore.buildBackup(db);
      expect(backup['schema_version'], schema.kDatabaseVersion);

      final other = await openTestDb();
      addTearDown(other.close);
      final result = await BackupRestore.restoreFromJson(other, jsonEncode(backup));
      expect(result.success, isTrue, reason: result.message);

      expect((await other.query('loans')).single['direction'], 'borrow');
      final d = (await other.query('bank_deposits')).single;
      expect(d['closed_date'], '2026-06-01');
      expect(d['actual_interest'], 12.5);
      final t = (await other.query('transactions', where: "type = 'transfer'")).single;
      expect(t['ref_type'], 'deposit_open');
      expect(t['ref_id'], dep);
      expect(t['target_wallet_id'], isNull);
    });

    test('backup v3 (không có cột v4) khôi phục vào DB v4: loans.direction = lend', () async {
      final db = await openTestDb();
      addTearDown(db.close);
      final content = jsonEncode({
        'schema_version': 3,
        'categories': [
          {'id': 1, 'name': 'Ăn', 'type': 'expense', 'is_default': 1},
        ],
        'transactions': [
          {'id': 1, 'type': 'expense', 'amount': 9, 'category_id': 1, 'date': '2026-01-01',
           'created_at': 'x', 'updated_at': 'x'},
        ],
        'borrowers': [
          {'id': 1, 'name': 'An'},
        ],
        'loans': [
          {'id': 1, 'borrower_id': 1, 'amount': 100.0, 'loan_date': '2026-01-01',
           'expected_return_date': '2026-02-01', 'status': 'unpaid',
           'created_at': 'x', 'updated_at': 'x'},
        ],
        'banks': [
          {'id': 1, 'code': 'MB', 'name': 'MB'},
        ],
        'bank_deposits': [
          {'id': 1, 'bank_id': 1, 'amount': 50.0, 'start_date': '2026-01-01',
           'due_date': '2026-04-01', 'status': 'closed', 'created_at': 'x', 'updated_at': 'x'},
        ],
      });
      final result = await BackupRestore.restoreFromJson(db, content);
      expect(result.success, isTrue, reason: result.message);
      expect((await db.query('loans')).single['direction'], 'lend');
      final dep = (await db.query('bank_deposits')).single;
      expect(dep['closed_date'], isNull);
      expect(dep['actual_interest'], isNull);
      expect((await db.query('transactions')).single['ref_type'], isNull);
    });
  });
}
