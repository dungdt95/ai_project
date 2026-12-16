import 'package:sqflite/sqflite.dart' show ConflictAlgorithm;
import '../database/app_database.dart';
import '../models/pending_bank_transaction.dart';
import '../models/wallet.dart';

/// Lỗi nghiệp vụ khi xử lý giao dịch ngân hàng chờ duyệt.
class PendingBankTxException implements Exception {
  final String message;
  const PendingBankTxException(this.message);
  @override
  String toString() => message;
}

class PendingBankTxRepository {
  final _db = AppDatabase();

  /// Chèn gợi ý mới nếu `dedupe_hash` chưa tồn tại; trả về `id` nếu mới, `null` nếu trùng.
  Future<int?> insertIfNew(PendingBankTransaction item) async {
    final db = await _db.database;
    return db.transaction((txn) async {
      final existing = await txn.query(
        'pending_bank_transactions',
        columns: ['id'],
        where: 'dedupe_hash = ?',
        whereArgs: [item.dedupeHash],
        limit: 1,
      );
      if (existing.isNotEmpty) return null;

      final map = item.toMap()..remove('id');
      final id = await txn.insert(
        'pending_bank_transactions',
        map,
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      return id > 0 ? id : null;
    });
  }

  /// Danh sách giao dịch đang chờ duyệt, mới nhất lên trước.
  Future<List<PendingBankTransaction>> getPending() async {
    final db = await _db.database;
    final rows = await db.rawQuery('''
      SELECT p.*,
             c.name AS cat_name, c.icon AS cat_icon, c.color AS cat_color,
             w.name AS wallet_name
      FROM pending_bank_transactions p
      LEFT JOIN categories c ON p.suggested_category_id = c.id
      LEFT JOIN wallets w ON p.suggested_wallet_id = w.id
      WHERE p.status = ?
      ORDER BY p.received_at DESC, p.id DESC
    ''', [PendingBankStatus.pending]);
    return rows.map(PendingBankTransaction.fromMap).toList();
  }

  Future<int> countPending() async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM pending_bank_transactions WHERE status = ?',
      [PendingBankStatus.pending],
    );
    return (rows.first['n'] as int?) ?? 0;
  }

  /// Duyệt một giao dịch chờ thành chi tiêu thực tế trong `transactions`.
  /// Trả về `created_tx_id`, hoặc `null` nếu bản ghi không còn ở trạng thái `'pending'`.
  Future<int?> approve({
    required int pendingId,
    required double amount,
    required int categoryId,
    required int walletId,
    required String date,
    String? note,
    DateTime? now,
  }) async {
    if (amount <= 0) {
      throw const PendingBankTxException('Số tiền phải lớn hơn 0');
    }
    final db = await _db.database;
    final timestamp = (now ?? DateTime.now()).toIso8601String();

    return db.transaction((txn) async {
      final pendingRows = await txn.query(
        'pending_bank_transactions',
        columns: ['id'],
        where: 'id = ? AND status = ?',
        whereArgs: [pendingId, PendingBankStatus.pending],
        limit: 1,
      );
      if (pendingRows.isEmpty) return null;

      final walletRows = await txn.query(
        'wallets',
        columns: ['type'],
        where: 'id = ?',
        whereArgs: [walletId],
        limit: 1,
      );
      if (walletRows.isEmpty) {
        throw const PendingBankTxException('Ví được chọn không tồn tại');
      }
      final walletType = walletRows.first['type'] as String? ?? WalletTypes.bank;
      final paymentMethod = WalletTypes.paymentMethod(walletType);

      final txId = await txn.insert('transactions', {
        'type': 'expense',
        'amount': amount,
        'category_id': categoryId,
        'wallet_id': walletId,
        'payment_method': paymentMethod,
        'date': date,
        'note': note,
        'ref_type': null,
        'ref_id': null,
        'created_at': timestamp,
        'updated_at': timestamp,
      });

      await txn.update(
        'pending_bank_transactions',
        {
          'status': PendingBankStatus.approved,
          'created_tx_id': txId,
        },
        where: 'id = ?',
        whereArgs: [pendingId],
      );
      return txId;
    });
  }

  /// Bỏ qua một giao dịch đang chờ duyệt. Trả về `true` nếu có cập nhật.
  Future<bool> dismiss(int pendingId) async {
    final db = await _db.database;
    final updated = await db.update(
      'pending_bank_transactions',
      {'status': PendingBankStatus.dismissed},
      where: 'id = ? AND status = ?',
      whereArgs: [pendingId, PendingBankStatus.pending],
    );
    return updated > 0;
  }

  /// Bỏ qua toàn bộ giao dịch đang chờ duyệt.
  Future<int> dismissAllPending() async {
    final db = await _db.database;
    return db.update(
      'pending_bank_transactions',
      {'status': PendingBankStatus.dismissed},
      where: 'status = ?',
      whereArgs: [PendingBankStatus.pending],
    );
  }

  /// Dọn các bản ghi đã xử lý (`approved` / `dismissed`) cũ hơn [days] ngày.
  Future<int> pruneOldHandled({int days = 30, DateTime? now}) async {
    final db = await _db.database;
    final cutoff = (now ?? DateTime.now()).subtract(Duration(days: days)).toIso8601String();
    return db.delete(
      'pending_bank_transactions',
      where: 'status != ? AND received_at < ?',
      whereArgs: [PendingBankStatus.pending, cutoff],
    );
  }
}
