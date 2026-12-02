import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _ts = '2026-01-01T00:00:00.000';

Future<int> categoryId(Database db, String name, String type) async {
  final rows = await db.query('categories',
      where: 'name = ? AND type = ?', whereArgs: [name, type], limit: 1);
  return rows.first['id'] as int;
}

Future<int> addTx(
  Database db, {
  required String type,
  required double amount,
  required String date,
  String? paymentMethod,
  String? note,
  int? categoryId,
}) async {
  final cat = categoryId ??
      (await db.query('categories', where: 'type = ?', whereArgs: [type], limit: 1)).first['id']
          as int;
  return db.insert('transactions', {
    'type': type,
    'amount': amount,
    'category_id': cat,
    'date': date,
    'note': note,
    'payment_method': paymentMethod,
    'created_at': _ts,
    'updated_at': _ts,
  });
}

Future<int> addBorrower(Database db, [String name = 'An']) =>
    db.insert('borrowers', {'name': name});

Future<int> addLoan(
  Database db, {
  required int borrowerId,
  required double amount,
  String due = '2099-01-01',
  String status = 'unpaid',
}) =>
    db.insert('loans', {
      'borrower_id': borrowerId,
      'amount': amount,
      'loan_date': '2026-01-01',
      'expected_return_date': due,
      'status': status,
      'created_at': _ts,
      'updated_at': _ts,
    });

Future<int> addPayment(Database db, int loanId, double amount, [String date = '2026-02-01']) =>
    db.insert('loan_payments', {'loan_id': loanId, 'amount': amount, 'paid_date': date});

Future<int> addDeposit(
  Database db, {
  required double amount,
  String status = 'active',
  String due = '2099-01-01',
}) async {
  final bank = (await db.query('banks', limit: 1)).first['id'] as int;
  return db.insert('bank_deposits', {
    'bank_id': bank,
    'amount': amount,
    'start_date': '2026-01-01',
    'due_date': due,
    'status': status,
    'created_at': _ts,
    'updated_at': _ts,
  });
}
