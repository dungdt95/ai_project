import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _ts = '2026-01-01T00:00:00.000';

Future<int> categoryId(Database db, String name, String type) async {
  final rows = await db.query('categories',
      where: 'name = ? AND type = ?', whereArgs: [name, type], limit: 1);
  return rows.first['id'] as int;
}

/// Id ví đầu tiên của loại [type] (`cash` / `bank` / `credit` / `ewallet`).
Future<int> walletOfType(Database db, String type) async {
  final rows = await db.query('wallets', where: 'type = ?', whereArgs: [type], orderBy: 'id', limit: 1);
  return rows.first['id'] as int;
}

/// Thêm giao dịch. Không truyền [walletId] thì suy ra ví theo [paymentMethod] như migration
/// (`qr` → bank, `credit` → credit, còn lại → cash).
Future<int> addTx(
  Database db, {
  required String type,
  required double amount,
  required String date,
  String? paymentMethod,
  String? note,
  int? categoryId,
  int? walletId,
  int? targetWalletId,
}) async {
  final cat = categoryId ??
      (await db.query('categories', where: 'type = ?', whereArgs: [type], limit: 1)).first['id']
          as int;
  final wallet = walletId ??
      (type == 'transfer'
          ? null
          : await walletOfType(
              db, paymentMethod == 'qr' ? 'bank' : (paymentMethod == 'credit' ? 'credit' : 'cash')));
  return db.insert('transactions', {
    'type': type,
    'amount': amount,
    'category_id': cat,
    'date': date,
    'note': note,
    'payment_method': paymentMethod,
    'wallet_id': wallet,
    'target_wallet_id': targetWalletId,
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
