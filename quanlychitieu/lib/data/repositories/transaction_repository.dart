import '../database/app_database.dart';
import '../models/transaction.dart';
import '../models/transaction_filter.dart';
import '../models/category.dart';
import '../../core/utils/payment_method.dart';

/// Escape `%`, `_`, `\` để dùng trong `LIKE ? ESCAPE '\'`.
String escapeLike(String input) => input.replaceAllMapped(
      RegExp(r'[\\%_]'),
      (m) => '\\${m[0]}',
    );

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
      SELECT t.*, c.name AS cat_name, c.icon AS cat_icon, c.color AS cat_color
      FROM transactions t
      LEFT JOIN categories c ON t.category_id = c.id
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

  Future<int> insert(Transaction t) async {
    final db = await _db.database;
    return db.insert('transactions', t.toMap());
  }

  Future<void> update(Transaction t) async {
    final db = await _db.database;
    await db.update('transactions', t.toMap(), where: 'id = ?', whereArgs: [t.id]);
  }

  Future<void> delete(int id) async {
    final db = await _db.database;
    await db.delete('transactions', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, dynamic>>> getCategoryTotals(String type, String startDate, String endDate) async {
    final db = await _db.database;
    return db.rawQuery('''
      SELECT c.name, c.color, c.icon, SUM(t.amount) as total
      FROM transactions t
      JOIN categories c ON t.category_id = c.id
      WHERE t.type = ? AND t.date >= ? AND t.date <= ?
      GROUP BY c.id
      ORDER BY total DESC
    ''', [type, startDate, endDate]);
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
      WHERE date >= ?
      GROUP BY month
      ORDER BY month ASC
    ''', [startDate]);
  }
}
