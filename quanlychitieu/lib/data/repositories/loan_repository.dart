import 'package:sqflite/sqflite.dart';
import '../database/app_database.dart';
import '../models/loan.dart';
import '../models/loan_payment.dart';
import '../models/borrower.dart';
import '../models/transaction.dart' show TxRef;
import '../../core/utils/formatters.dart';
import 'linked_transactions.dart';

class LoanRepository {
  final _db = AppDatabase();

  Future<List<Loan>> getAll({int? borrowerId, int? id, String? direction}) async {
    final db = await _db.database;
    final conditions = <String>[];
    final args = <Object?>[];
    if (borrowerId != null) {
      conditions.add('l.borrower_id = ?');
      args.add(borrowerId);
    }
    if (id != null) {
      conditions.add('l.id = ?');
      args.add(id);
    }
    if (direction != null) {
      conditions.add('l.direction = ?');
      args.add(direction);
    }
    final maps = await db.rawQuery('''
      SELECT l.*, b.name as borrower_name, b.phone as borrower_phone
      FROM loans l
      LEFT JOIN borrowers b ON l.borrower_id = b.id
      ${conditions.isNotEmpty ? 'WHERE ${conditions.join(' AND ')}' : ''}
      ORDER BY l.expected_return_date ASC
    ''', args);

    final loans = <Loan>[];
    for (final m in maps) {
      final loan = Loan.fromMap(m);
      loan.borrower = Borrower(
        id: m['borrower_id'] as int?,
        name: m['borrower_name'] as String? ?? '',
        phone: m['borrower_phone'] as String?,
      );
      loan.payments = await getPayments(loan.id!);
      loans.add(loan);
    }
    return loans;
  }

  /// Khoản vay chưa `paid` có hạn trả trong tháng ([year], [month]).
  Future<List<Loan>> getDueInMonth(int year, int month) async {
    final db = await _db.database;
    final maps = await db.rawQuery('''
      SELECT l.*, b.name as borrower_name, b.phone as borrower_phone
      FROM loans l
      LEFT JOIN borrowers b ON l.borrower_id = b.id
      WHERE l.status != 'paid' AND l.expected_return_date >= ? AND l.expected_return_date <= ?
      ORDER BY l.expected_return_date ASC
    ''', [toIso(DateTime(year, month, 1)), toIso(DateTime(year, month + 1, 0))]);
    final loans = <Loan>[];
    for (final m in maps) {
      final loan = Loan.fromMap(m);
      loan.borrower = Borrower(
        id: m['borrower_id'] as int?,
        name: m['borrower_name'] as String? ?? '',
        phone: m['borrower_phone'] as String?,
      );
      loan.payments = await getPayments(loan.id!);
      loans.add(loan);
    }
    return loans;
  }

  Future<Loan?> getById(int id) async {
    final loans = await getAll(id: id);
    return loans.isEmpty ? null : loans.first;
  }

  Future<List<LoanPayment>> getPayments(int loanId) async {
    final db = await _db.database;
    final maps = await db.query(
      'loan_payments',
      where: 'loan_id = ?',
      whereArgs: [loanId],
      orderBy: 'paid_date DESC, id DESC',
    );
    return maps.map(LoanPayment.fromMap).toList();
  }

  static const _loanRefs = [TxRef.loanOut, TxRef.loanIn];

  /// Thêm khoản vay. [walletId] ≠ null: cho vay → trích tiền từ ví (`loan_out`), đi vay →
  /// nhận tiền vào ví (`loan_in`), cùng một transaction với việc ghi khoản vay.
  Future<int> insert(Loan l, {int? walletId}) async {
    final db = await _db.database;
    return db.transaction((txn) async {
      final id = await txn.insert('loans', l.toMap());
      if (walletId != null) {
        final name = await _borrowerName(txn, l.borrowerId);
        await LinkedTransactions.insert(txn,
            refType: l.isBorrow ? TxRef.loanIn : TxRef.loanOut,
            refId: id,
            type: 'transfer',
            amount: l.amount,
            date: l.loanDate,
            note: l.isBorrow ? 'Vay từ $name' : 'Cho $name vay',
            walletId: l.isBorrow ? null : walletId,
            targetWalletId: l.isBorrow ? walletId : null);
      }
      return id;
    });
  }

  Future<String> _borrowerName(DatabaseExecutor db, int borrowerId) async {
    final rows =
        await db.query('borrowers', columns: ['name'], where: 'id = ?', whereArgs: [borrowerId]);
    return rows.isEmpty ? '' : rows.first['name'] as String;
  }

  Future<void> update(Loan l) async {
    final db = await _db.database;
    // Tính lại trạng thái vì số tiền gốc/hạn trả có thể đã đổi (form sửa luôn gửi 'unpaid').
    await db.transaction((txn) async {
      await txn.update('loans', l.toMap(), where: 'id = ?', whereArgs: [l.id]);
      await LinkedTransactions.updateFor(txn, _loanRefs, l.id!,
          amount: l.amount, date: l.loanDate);
      await _recalcStatus(txn, l.id!);
    });
  }

  Future<void> updateStatus(int id, String status) async {
    final db = await _db.database;
    await db.update('loans', {
      'status': status,
      'updated_at': DateTime.now().toIso8601String(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  /// Xóa khoản vay cùng mọi giao dịch liên kết (của khoản vay lẫn các lần trả, vì
  /// `loan_payments` bị xóa theo ON DELETE CASCADE).
  Future<void> delete(int id) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      final payments = await txn.query('loan_payments',
          columns: ['id'], where: 'loan_id = ?', whereArgs: [id]);
      await LinkedTransactions.deleteForMany(
          txn, TxRef.loanPayment, [for (final p in payments) p['id'] as int]);
      await LinkedTransactions.deleteFor(txn, _loanRefs, id);
      await txn.delete('loans', where: 'id = ?', whereArgs: [id]);
    });
  }

  /// Ghi nhận một lần trả. [walletId] ≠ null: cho vay → tiền về ví, đi vay → tiền ra khỏi ví.
  Future<int> insertPayment(LoanPayment p, {int? walletId}) async {
    final db = await _db.database;
    return db.transaction((txn) async {
      final paymentId = await txn.insert('loan_payments', p.toMap());
      if (walletId != null) {
        final rows = await txn.query('loans', where: 'id = ?', whereArgs: [p.loanId]);
        if (rows.isNotEmpty) {
          final loan = Loan.fromMap(rows.first);
          final name = await _borrowerName(txn, loan.borrowerId);
          await LinkedTransactions.insert(txn,
              refType: TxRef.loanPayment,
              refId: paymentId,
              type: 'transfer',
              amount: p.amount,
              date: p.paidDate,
              note: loan.isBorrow ? 'Trả nợ cho $name' : '$name trả nợ',
              walletId: loan.isBorrow ? walletId : null,
              targetWalletId: loan.isBorrow ? null : walletId);
        }
      }
      await _recalcStatus(txn, p.loanId);
      return paymentId;
    });
  }

  Future<void> deletePayment(int paymentId, int loanId) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      await LinkedTransactions.deleteFor(txn, [TxRef.loanPayment], paymentId);
      await txn.delete('loan_payments', where: 'id = ?', whereArgs: [paymentId]);
      await _recalcStatus(txn, loanId);
    });
  }

  /// Khoản vay của giao dịch liên kết (xem [LinkedTransactions.loanIdOf]).
  Future<int?> loanIdForRef(String refType, int refId) async {
    final db = await _db.database;
    return LinkedTransactions.loanIdOf(db, refType, refId);
  }

  Future<void> _recalcStatus(DatabaseExecutor db, int loanId) async {
    final loanMaps = await db.query('loans', where: 'id = ?', whereArgs: [loanId]);
    if (loanMaps.isEmpty) return;
    final loan = Loan.fromMap(loanMaps.first);

    final result = await db.rawQuery(
      'SELECT SUM(amount) as total FROM loan_payments WHERE loan_id = ?',
      [loanId],
    );
    final totalPaid = (result.first['total'] as num? ?? 0).toDouble();

    // Quá hạn khi hôm nay đã qua ngày dự kiến trả (so sánh chuỗi yyyy-MM-dd), kể cả khi đã
    // trả một phần; "đã trả một phần" vẫn suy ra từ tổng đã trả.
    final overdue = toIso(DateTime.now()).compareTo(loan.expectedReturnDate) > 0;
    final String status;
    if (totalPaid >= loan.amount) {
      status = 'paid';
    } else if (overdue) {
      status = 'overdue';
    } else {
      status = totalPaid > 0 ? 'partial' : 'unpaid';
    }
    await db.update('loans', {'status': status, 'updated_at': DateTime.now().toIso8601String()},
        where: 'id = ?', whereArgs: [loanId]);
  }

  Future<void> checkAndMarkOverdue() async {
    final db = await _db.database;
    final today = toIso(DateTime.now());
    await db.rawUpdate('''
      UPDATE loans
      SET status = 'overdue', updated_at = ?
      WHERE status IN ('unpaid', 'partial') AND expected_return_date < ?
    ''', [DateTime.now().toIso8601String(), today]);
  }

  /// Tóm tắt theo người, chỉ tính khoản vay chiều [direction]. Hiện người đã có khoản vay
  /// chiều này (kể cả đã trả đủ) và người chưa có khoản vay nào (mới thêm, để còn chọn
  /// tạo khoản vay); người chỉ có khoản vay ở chiều kia thì không hiện.
  Future<List<Map<String, dynamic>>> getBorrowerSummary(
      [String direction = LoanDirection.lend]) async {
    final db = await _db.database;
    return db.rawQuery('''
      SELECT b.id, b.name, b.phone,
             COUNT(l.id) as total_loans,
             COALESCE(SUM(l.amount), 0) as total_lent,
             COALESCE(SUM(p_sum.paid), 0) as total_paid,
             COALESCE(SUM(l.amount), 0) - COALESCE(SUM(p_sum.paid), 0) as outstanding,
             COALESCE(SUM(CASE WHEN l.status != 'paid' THEN 1 ELSE 0 END), 0) as open_loans
      FROM borrowers b
      LEFT JOIN loans l ON b.id = l.borrower_id AND l.direction = ?
      LEFT JOIN (
        SELECT loan_id, SUM(amount) as paid FROM loan_payments GROUP BY loan_id
      ) p_sum ON l.id = p_sum.loan_id
      WHERE l.id IS NOT NULL
         OR NOT EXISTS (SELECT 1 FROM loans x WHERE x.borrower_id = b.id)
      GROUP BY b.id
      ORDER BY outstanding DESC, b.name ASC
    ''', [direction]);
  }

  /// Tổng còn phải thu (lend) / còn phải trả (borrow) của các khoản chưa `paid`. Gom
  /// `loan_payments` theo khoản trước khi JOIN để nhiều lần trả không nhân đôi số tiền gốc.
  /// [asOf] (yyyy-MM-dd) ≠ null → bỏ khoản có ngày vay sau ngày đó (ví chưa bị ghi nhận).
  Future<double> getTotalOutstanding([String direction = LoanDirection.lend, String? asOf]) async {
    final db = await _db.database;
    final result = await db.rawQuery('''
      SELECT COALESCE(SUM(MAX(l.amount - COALESCE(p.paid, 0), 0)), 0) AS outstanding
      FROM loans l
      LEFT JOIN (
        SELECT loan_id, SUM(amount) AS paid FROM loan_payments GROUP BY loan_id
      ) p ON p.loan_id = l.id
      WHERE l.status != 'paid' AND l.direction = ?${asOf == null ? '' : ' AND l.loan_date <= ?'}
    ''', [direction, if (asOf != null) asOf]);
    return (result.first['outstanding'] as num).toDouble();
  }
}
