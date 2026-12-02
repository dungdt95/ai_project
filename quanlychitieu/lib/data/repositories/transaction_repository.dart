import 'package:sqflite/sqflite.dart' show DatabaseExecutor;
import '../database/app_database.dart';
import '../models/transaction.dart';
import '../models/transaction_filter.dart';
import '../models/category.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/payment_method.dart';

/// Escape `%`, `_`, `\` để dùng trong `LIKE ? ESCAPE '\'`.
String escapeLike(String input) => input.replaceAllMapped(
      RegExp(r'[\\%_]'),
      (m) => '\\${m[0]}',
    );

/// Lỗi dữ liệu giao dịch; [message] là tiếng Việt, hiển thị được cho người dùng.
class TransactionException implements Exception {
  final String message;
  const TransactionException(this.message);
  @override
  String toString() => message;
}

class DailyTotal {
  final double income;
  final double expense;
  const DailyTotal({this.income = 0, this.expense = 0});
}

class TransactionRepository {
  final _db = AppDatabase();

  Future<List<Transaction>> getAll([TransactionFilter filter = const TransactionFilter()]) async {
    final db = await _db.database;
    final conditions = <String>[];
    final args = <Object?>[];

    if (filter.type != null) {
      conditions.add('t.type = ?');
      args.add(filter.type);
    }
    if (filter.startDate != null) {
      conditions.add('t.date >= ?');
      args.add(filter.startDate);
    }
    if (filter.endDate != null) {
      conditions.add('t.date <= ?');
      args.add(filter.endDate);
    }
    if (filter.categoryId != null) {
      conditions.add('t.category_id = ?');
      args.add(filter.categoryId);
    }
    final keyword = filter.keyword?.trim();
    if (keyword != null && keyword.isNotEmpty) {
      final pattern = '%${escapeLike(keyword)}%';
      conditions.add(r"(t.note LIKE ? ESCAPE '\' OR c.name LIKE ? ESCAPE '\')");
      args
        ..add(pattern)
        ..add(pattern);
    }
    if (filter.paymentMethod != null) {
      if (filter.paymentMethod == PaymentMethods.cash) {
        // Giao dịch cũ có thể không ghi phương thức: coi là tiền mặt.
        conditions.add('(t.payment_method = ? OR t.payment_method IS NULL)');
      } else {
        conditions.add('t.payment_method = ?');
      }
      args.add(filter.paymentMethod);
    }
    if (filter.walletId != null) {
      // Chuyển tiền xuất hiện ở cả ví nguồn lẫn ví đích.
      conditions.add('(t.wallet_id = ? OR t.target_wallet_id = ?)');
      args
        ..add(filter.walletId)
        ..add(filter.walletId);
    }
    if (filter.minAmount != null) {
      conditions.add('t.amount >= ?');
      args.add(filter.minAmount);
    }
    if (filter.maxAmount != null) {
      conditions.add('t.amount <= ?');
      args.add(filter.maxAmount);
    }

    final where = conditions.isNotEmpty ? 'WHERE ${conditions.join(' AND ')}' : '';
    final maps = await db.rawQuery('''
      SELECT t.*, c.name AS cat_name, c.icon AS cat_icon, c.color AS cat_color,
             w.name AS wallet_name, tw.name AS target_wallet_name
      FROM transactions t
      LEFT JOIN categories c ON t.category_id = c.id
      LEFT JOIN wallets w ON t.wallet_id = w.id
      LEFT JOIN wallets tw ON t.target_wallet_id = tw.id
      $where
      ORDER BY t.date DESC, t.created_at DESC
    ''', args);

    return maps.map((m) {
      final tx = Transaction.fromMap(m);
      tx.category = Category(
        id: m['category_id'] as int?,
        name: m['cat_name'] as String? ?? '',
        type: tx.type,
        icon: m['cat_icon'] as String? ?? 'category',
        color: m['cat_color'] as String? ?? '#9E9E9E',
      );
      return tx;
    }).toList();
  }

  /// Chuyển tiền: khác ví, số tiền > 0. Hai ví đều bắt buộc, trừ giao dịch liên kết
  /// (`ref_type` khác null) được phép một phía NULL = tiền đi/vào tài sản ngoài ví; không
  /// bao giờ cả hai NULL.
  void _validate(Transaction t) {
    if (t.type != 'transfer') return;
    final bothSides = t.walletId != null && t.targetWalletId != null;
    final eitherSide = t.walletId != null || t.targetWalletId != null;
    if (!(bothSides || (t.refType != null && eitherSide))) {
      throw const TransactionException('Chọn ví nguồn và ví đích');
    }
    if (t.walletId == t.targetWalletId) {
      throw const TransactionException('Ví nguồn và ví đích phải khác nhau');
    }
    if (t.amount <= 0) {
      throw const TransactionException('Số tiền chuyển phải lớn hơn 0');
    }
  }

  Future<int> insert(Transaction t) async {
    _validate(t);
    final db = await _db.database;
    return db.insert('transactions', t.toMap());
  }

  Future<void> update(Transaction t) async {
    _validate(t);
    final db = await _db.database;
    await _rejectLinked(db, t.id!);
    await db.update('transactions', t.toMap(), where: 'id = ?', whereArgs: [t.id]);
  }

  Future<void> delete(int id) async {
    final db = await _db.database;
    await _rejectLinked(db, id);
    await db.delete('transactions', where: 'id = ?', whereArgs: [id]);
  }

  /// Giao dịch liên kết sổ/khoản vay chỉ đổi qua sổ/khoản vay đó (repo tương ứng), không
  /// sửa/xóa trực tiếp để số dư ví và dư nợ không lệch nhau.
  Future<void> _rejectLinked(DatabaseExecutor db, int id) async {
    final rows = await db.query('transactions',
        columns: ['ref_type'], where: 'id = ?', whereArgs: [id]);
    if (rows.isNotEmpty && rows.first['ref_type'] != null) {
      throw const TransactionException(
          'Giao dịch này được tạo từ sổ tiết kiệm/khoản vay, hãy sửa tại đó');
    }
  }

  Future<List<Map<String, dynamic>>> getCategoryTotals(String type, String startDate, String endDate) async {
    final db = await _db.database;
    return db.rawQuery('''
      SELECT c.name, c.color, c.icon, SUM(t.amount) as total
      FROM transactions t
      JOIN categories c ON t.category_id = c.id
      WHERE t.type = ? AND t.type IN ('income', 'expense') AND t.date >= ? AND t.date <= ?
      GROUP BY c.id
      ORDER BY total DESC
    ''', [type, startDate, endDate]);
  }

  /// Tổng thu/chi theo từng ngày của tháng, khóa là `yyyy-MM-dd`. Không gồm `transfer`;
  /// ngày không có giao dịch thì không có mặt trong map.
  Future<Map<String, DailyTotal>> getDailyTotals(int year, int month) async {
    final db = await _db.database;
    final start = toIso(DateTime(year, month, 1));
    final end = toIso(DateTime(year, month + 1, 0));
    final rows = await db.rawQuery('''
      SELECT date,
             SUM(CASE WHEN type = 'income' THEN amount ELSE 0 END) AS income,
             SUM(CASE WHEN type = 'expense' THEN amount ELSE 0 END) AS expense
      FROM transactions
      WHERE type IN ('income', 'expense') AND date >= ? AND date <= ?
      GROUP BY date
    ''', [start, end]);
    return {
      for (final r in rows)
        r['date'] as String: DailyTotal(
          income: (r['income'] as num).toDouble(),
          expense: (r['expense'] as num).toDouble(),
        ),
    };
  }

  /// Thu/chi theo tháng của [months] tháng gần nhất (tính cả tháng hiện tại).
  Future<List<Map<String, dynamic>>> getMonthlyTotals(int months, {DateTime? now}) async {
    final db = await _db.database;
    final today = now ?? DateTime.now();
    final first = DateTime(today.year, today.month - (months - 1), 1);
    final startDate = '${first.year}-${first.month.toString().padLeft(2, '0')}-01';
    return db.rawQuery('''
      SELECT strftime('%Y-%m', date) as month,
             SUM(CASE WHEN type='income' THEN amount ELSE 0 END) as income,
             SUM(CASE WHEN type='expense' THEN amount ELSE 0 END) as expense
      FROM transactions
      WHERE date >= ? AND type IN ('income', 'expense')
      GROUP BY month
      ORDER BY month ASC
    ''', [startDate]);
  }
}
