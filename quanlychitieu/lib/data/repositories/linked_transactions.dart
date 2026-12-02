import 'package:sqflite/sqflite.dart';
import '../database/schema.dart' show ensureTransferCategory;
import '../models/transaction.dart';
import '../models/wallet.dart';
import 'transaction_repository.dart' show TransactionException;

/// Giao dịch liên kết với sổ tiết kiệm / khoản vay (`ref_type` + `ref_id`).
/// Mọi hàm nhận [DatabaseExecutor] để repo gọi trong **cùng** `db.transaction` với thao tác
/// ghi sổ/khoản vay: hoặc cả hai thành công, hoặc cả hai rollback.
class LinkedTransactions {
  /// Thêm một giao dịch liên kết. `transfer` dùng danh mục hệ thống "Chuyển tiền" và cho phép
  /// một phía ví NULL (tiền đi/vào tài sản ngoài ví); `income` cần [categoryId].
  static Future<int> insert(
    DatabaseExecutor db, {
    required String refType,
    required int refId,
    required String type,
    required double amount,
    required String date,
    String? note,
    int? walletId,
    int? targetWalletId,
    int? categoryId,
  }) async {
    if (amount <= 0) throw const TransactionException('Số tiền phải lớn hơn 0');
    if (type == 'transfer') {
      if (walletId == null && targetWalletId == null) {
        throw const TransactionException('Chọn ví cho giao dịch');
      }
      if (walletId == targetWalletId) {
        throw const TransactionException('Ví nguồn và ví đích phải khác nhau');
      }
    }
    final category = categoryId ?? await ensureTransferCategory(db);
    String? paymentMethod;
    final wallet = walletId ?? targetWalletId;
    if (type != 'transfer' && wallet != null) {
      final rows = await db.query('wallets', columns: ['type'], where: 'id = ?', whereArgs: [wallet]);
      if (rows.isNotEmpty) paymentMethod = WalletTypes.paymentMethod(rows.first['type'] as String);
    }
    final now = DateTime.now().toIso8601String();
    return db.insert('transactions', {
      'type': type,
      'amount': amount,
      'category_id': category,
      'date': date,
      'note': note,
      'payment_method': paymentMethod,
      'wallet_id': walletId,
      'target_wallet_id': targetWalletId,
      'ref_type': refType,
      'ref_id': refId,
      'created_at': now,
      'updated_at': now,
    });
  }

  static String _in(List<String> refTypes) => List.filled(refTypes.length, '?').join(',');

  /// Xóa mọi giao dịch liên kết của một sổ/khoản vay/lần trả.
  static Future<void> deleteFor(DatabaseExecutor db, List<String> refTypes, int refId) =>
      db.delete('transactions',
          where: 'ref_type IN (${_in(refTypes)}) AND ref_id = ?', whereArgs: [...refTypes, refId]);

  static Future<void> deleteForMany(
      DatabaseExecutor db, String refType, List<int> refIds) async {
    for (final id in refIds) {
      await deleteFor(db, [refType], id);
    }
  }

  /// Đồng bộ số tiền/ngày khi người dùng sửa sổ hoặc khoản vay. Không có giao dịch liên kết
  /// (dữ liệu cũ, hoặc không chọn ví) thì không làm gì.
  static Future<void> updateFor(
    DatabaseExecutor db,
    List<String> refTypes,
    int refId, {
    double? amount,
    String? date,
  }) async {
    final values = <String, Object?>{
      if (amount != null) 'amount': amount,
      if (date != null) 'date': date,
    };
    if (values.isEmpty) return;
    values['updated_at'] = DateTime.now().toIso8601String();
    await db.update('transactions', values,
        where: 'ref_type IN (${_in(refTypes)}) AND ref_id = ?', whereArgs: [...refTypes, refId]);
  }

  /// Danh mục thu nhập cho lãi tiết kiệm: "Đầu tư", không có thì "Khác", không có nữa thì
  /// danh mục thu nhập đầu tiên; chưa có danh mục thu nào thì tạo "Đầu tư".
  static Future<int> interestCategoryId(DatabaseExecutor db) async {
    for (final name in const ['Đầu tư', 'Khác']) {
      final rows = await db.query('categories',
          columns: ['id'],
          where: "name = ? AND type = 'income'",
          whereArgs: [name],
          orderBy: 'id',
          limit: 1);
      if (rows.isNotEmpty) return rows.first['id'] as int;
    }
    final any = await db.query('categories',
        columns: ['id'], where: "type = 'income'", orderBy: 'id', limit: 1);
    if (any.isNotEmpty) return any.first['id'] as int;
    return db.insert('categories', {
      'name': 'Đầu tư',
      'type': 'income',
      'icon': 'trending_up',
      'color': '#009688',
      'is_default': 1,
    });
  }

  /// Id khoản vay của giao dịch liên kết khoản vay (`loan_payment` trỏ tới lần trả).
  static Future<int?> loanIdOf(DatabaseExecutor db, String refType, int refId) async {
    if (refType == TxRef.loanPayment) {
      final rows = await db.query('loan_payments',
          columns: ['loan_id'], where: 'id = ?', whereArgs: [refId]);
      return rows.isEmpty ? null : rows.first['loan_id'] as int;
    }
    return TxRef.isLoan(refType) ? refId : null;
  }
}
