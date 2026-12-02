import 'package:sqflite/sqflite.dart' show DatabaseExecutor;
import '../database/app_database.dart';
import '../models/bank_deposit.dart';
import '../models/transaction.dart' show TxRef;
import 'linked_transactions.dart';
import '../models/bank.dart';
import '../../core/utils/formatters.dart';

class DepositRepository {
  final _db = AppDatabase();

  static const _selectWithBank = '''
    SELECT d.*, b.code as bank_code, b.name as bank_name, b.logo as bank_logo
    FROM bank_deposits d
    LEFT JOIN banks b ON d.bank_id = b.id
  ''';

  BankDeposit _fromRow(Map<String, Object?> m) {
    final dep = BankDeposit.fromMap(m);
    dep.bank = Bank(
      id: m['bank_id'] as int?,
      code: m['bank_code'] as String? ?? '',
      name: m['bank_name'] as String? ?? '',
      logo: m['bank_logo'] as String?,
    );
    return dep;
  }

  Future<List<BankDeposit>> getAll({String? status}) async {
    final db = await _db.database;
    final maps = await db.rawQuery(
      '$_selectWithBank ${status != null ? 'WHERE d.status = ?' : ''} ORDER BY d.due_date ASC',
      [if (status != null) status],
    );
    return maps.map(_fromRow).toList();
  }

  Future<BankDeposit?> getById(int id) async {
    final db = await _db.database;
    final maps = await db.rawQuery('$_selectWithBank WHERE d.id = ?', [id]);
    return maps.isEmpty ? null : _fromRow(maps.first);
  }

  Future<List<BankDeposit>> getUpcoming(int days, {DateTime? now}) async {
    final db = await _db.database;
    final today = now ?? DateTime.now();
    final from = toIso(today);
    final to = toIso(DateTime(today.year, today.month, today.day + days));
    final maps = await db.rawQuery('''
      $_selectWithBank
      WHERE d.status = 'active' AND d.due_date <= ? AND d.due_date >= ?
      ORDER BY d.due_date ASC
    ''', [to, from]);
    return maps.map(_fromRow).toList();
  }

  /// Sổ đang `active` có ngày đáo hạn trong tháng ([year], [month]).
  Future<List<BankDeposit>> getDueInMonth(int year, int month) async {
    final db = await _db.database;
    final maps = await db.rawQuery('''
      $_selectWithBank
      WHERE d.status = 'active' AND d.due_date >= ? AND d.due_date <= ?
      ORDER BY d.due_date ASC
    ''', [toIso(DateTime(year, month, 1)), toIso(DateTime(year, month + 1, 0))]);
    return maps.map(_fromRow).toList();
  }

  /// Tổng gốc các sổ đang gửi. [asOf] (yyyy-MM-dd) ≠ null → bỏ sổ có ngày gửi sau ngày đó
  /// (ví chưa bị trích nên không được tính vào tài sản ròng hôm nay).
  Future<double> getTotalActive({String? asOf}) async {
    final db = await _db.database;
    final result = await db.rawQuery(
      "SELECT SUM(amount) as total FROM bank_deposits WHERE status = 'active'"
      "${asOf == null ? '' : ' AND start_date <= ?'}",
      [if (asOf != null) asOf],
    );
    return (result.first['total'] as num? ?? 0).toDouble();
  }

  static const _depositRefs = [TxRef.depositOpen, TxRef.depositClose, TxRef.depositInterest];

  Future<String> _bankName(DatabaseExecutor db, int bankId) async {
    final rows = await db.query('banks', columns: ['name'], where: 'id = ?', whereArgs: [bankId]);
    return rows.isEmpty ? '' : rows.first['name'] as String;
  }

  /// Thêm sổ. [fromWalletId] ≠ null → trích tiền gốc từ ví (chuyển ví → ngoài ví, ngày gửi)
  /// trong cùng transaction nên tài sản ròng không đổi. [fromWalletAmount] (mặc định = gốc)
  /// dùng khi tái tục mà một phần tiền chuyển thẳng từ sổ cũ; ≤ 0 thì không trích ví.
  Future<int> insert(BankDeposit d, {int? fromWalletId, double? fromWalletAmount}) async {
    final db = await _db.database;
    final walletAmount = fromWalletAmount ?? d.amount;
    return db.transaction((txn) async {
      final id = await txn.insert('bank_deposits', d.toMap());
      if (fromWalletId != null && walletAmount > 0) {
        await LinkedTransactions.insert(txn,
            refType: TxRef.depositOpen,
            refId: id,
            type: 'transfer',
            amount: walletAmount,
            date: d.startDate,
            note: 'Gửi tiết kiệm ${await _bankName(txn, d.bankId)}'.trim(),
            walletId: fromWalletId);
      }
      return id;
    });
  }

  /// Sửa sổ; số gốc/ngày gửi đổi thì giao dịch liên kết (trích ví, nhận gốc) đổi theo.
  /// Phần trích ví thay đổi đúng bằng mức chênh của gốc (giữ phần chuyển thẳng khi tái tục).
  Future<void> update(BankDeposit d) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      final oldRows = await txn.query('bank_deposits',
          columns: ['amount'], where: 'id = ?', whereArgs: [d.id]);
      final openRows = await txn.query('transactions',
          columns: ['amount'],
          where: 'ref_type = ? AND ref_id = ?',
          whereArgs: [TxRef.depositOpen, d.id]);
      await txn.update('bank_deposits', d.toMap(), where: 'id = ?', whereArgs: [d.id]);
      if (oldRows.isNotEmpty && openRows.isNotEmpty) {
        final oldAmount = (oldRows.first['amount'] as num).toDouble();
        final openAmount = (openRows.first['amount'] as num).toDouble();
        final newOpen = openAmount + d.amount - oldAmount;
        if (newOpen > 0) {
          await LinkedTransactions.updateFor(txn, [TxRef.depositOpen], d.id!,
              amount: newOpen, date: d.startDate);
        } else {
          await LinkedTransactions.deleteFor(txn, [TxRef.depositOpen], d.id!);
        }
      }
      await LinkedTransactions.updateFor(txn, [TxRef.depositClose], d.id!, amount: d.amount);
    });
  }

  /// Tất toán: lưu `closed_date`, `actual_interest`. [walletId] ≠ null → gốc về ví
  /// (`deposit_close`, bỏ qua nếu [receivePrincipal] = false) và lãi > 0 thành thu nhập
  /// (`deposit_interest`) vào ví đó.
  Future<void> close(
    int id, {
    required double actualInterest,
    int? walletId,
    bool receivePrincipal = true,
    DateTime? now,
  }) async {
    final db = await _db.database;
    final at = now ?? DateTime.now();
    final date = toIso(at);
    await db.transaction((txn) async {
      final rows = await txn.query('bank_deposits', where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) return;
      final dep = BankDeposit.fromMap(rows.first);
      if (dep.status == 'closed') return;
      final interest = actualInterest < 0 ? 0.0 : actualInterest;
      await txn.update(
          'bank_deposits',
          {
            'status': 'closed',
            'closed_date': date,
            'actual_interest': interest,
            'updated_at': at.toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [id]);
      if (walletId == null) return;
      final bank = await _bankName(txn, dep.bankId);
      if (receivePrincipal) {
        await LinkedTransactions.insert(txn,
            refType: TxRef.depositClose,
            refId: id,
            type: 'transfer',
            amount: dep.amount,
            date: date,
            note: 'Tất toán sổ $bank'.trim(),
            targetWalletId: walletId);
      }
      if (interest > 0) {
        await LinkedTransactions.insert(txn,
            refType: TxRef.depositInterest,
            refId: id,
            type: 'income',
            amount: interest,
            date: date,
            note: 'Lãi sổ $bank'.trim(),
            walletId: walletId,
            categoryId: await LinkedTransactions.interestCategoryId(txn));
      }
    });
  }

  /// Ví đã dùng để trích tiền khi mở sổ (null nếu sổ cũ không có giao dịch liên kết).
  Future<int?> openWalletId(int depositId) async {
    final db = await _db.database;
    final rows = await db.query('transactions',
        columns: ['wallet_id'],
        where: 'ref_type = ? AND ref_id = ?',
        whereArgs: [TxRef.depositOpen, depositId],
        limit: 1);
    return rows.isEmpty ? null : rows.first['wallet_id'] as int?;
  }

  Future<void> delete(int id) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      await LinkedTransactions.deleteFor(txn, _depositRefs, id);
      await txn.delete('bank_deposits', where: 'id = ?', whereArgs: [id]);
    });
  }
}
