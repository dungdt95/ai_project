import '../database/app_database.dart';
import '../models/budget.dart';
import '../models/transaction.dart';
import '../../core/utils/budget_level.dart';
import '../../core/utils/formatters.dart';

class BudgetRepository {
  final _db = AppDatabase();

  /// Mỗi danh mục (hoặc tổng) chỉ có một ngân sách: đã có thì cập nhật hạn mức.
  /// [categoryId] null = ngân sách tổng. Khớp với unique index `IFNULL(category_id, -1)`.
  Future<void> upsert(int? categoryId, double amount) async {
    final db = await _db.database;
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      final existing = await txn.rawQuery(
          'SELECT id FROM budgets WHERE IFNULL(category_id, -1) = ?', [categoryId ?? -1]);
      if (existing.isEmpty) {
        await txn.insert(
            'budgets', {'category_id': categoryId, 'amount': amount, 'updated_at': now});
      } else {
        await txn.update('budgets', {'amount': amount, 'updated_at': now},
            where: 'id = ?', whereArgs: [existing.first['id']]);
      }
    });
  }

  Future<void> delete(int id) async {
    final db = await _db.database;
    await db.delete('budgets', where: 'id = ?', whereArgs: [id]);
  }

  /// Mọi ngân sách kèm mức dùng của tháng ([year], [month]). Mức dùng theo §1: chi tiêu
  /// (gồm thẻ tín dụng), không gồm `transfer`. Ngân sách tổng đứng đầu.
  Future<List<BudgetStatus>> statusForMonth(int year, int month) async {
    final db = await _db.database;
    final start = toIso(DateTime(year, month, 1));
    final end = toIso(DateTime(year, month + 1, 0));
    final rows = await db.rawQuery('''
      SELECT b.*, c.name AS cat_name, c.icon AS cat_icon, c.color AS cat_color,
        COALESCE((
          SELECT SUM(t.amount) FROM transactions t
          WHERE t.type = 'expense' AND t.date >= ? AND t.date <= ?
            AND (b.category_id IS NULL OR t.category_id = b.category_id)
        ), 0) AS spent
      FROM budgets b
      LEFT JOIN categories c ON c.id = b.category_id
      ORDER BY (b.category_id IS NOT NULL), c.name
    ''', [start, end]);
    return rows
        .map((r) => BudgetStatus(
              budget: Budget.fromMap(r),
              categoryName: r['cat_name'] as String?,
              categoryIcon: r['cat_icon'] as String?,
              categoryColor: r['cat_color'] as String?,
              spent: (r['spent'] as num).toDouble(),
            ))
        .toList();
  }

  /// Gọi **sau khi** đã lưu [saved]. "Sau" = tổng hiện tại; "trước" = tổng trước lần lưu này:
  /// bỏ [saved] ra và, khi sửa, cộng lại bản cũ [previous] (nếu nó tính vào cùng ngân sách).
  /// Chỉ giao dịch chi tiêu thuộc tháng của [now] mới được xét. Trả các ngân sách (tổng/danh
  /// mục) vừa vượt ngưỡng.
  Future<List<BudgetAlert>> alertsAfterSave(Transaction saved,
      {Transaction? previous, DateTime? now}) async {
    final today = now ?? DateTime.now();
    if (saved.type != 'expense') return const [];
    final monthPrefix = toIso(DateTime(today.year, today.month, 1)).substring(0, 7);
    if (!saved.date.startsWith(monthPrefix)) return const [];

    bool counts(Transaction t, Budget b) =>
        t.type == 'expense' &&
        t.date.startsWith(monthPrefix) &&
        (b.categoryId == null || b.categoryId == t.categoryId);

    final statuses = await statusForMonth(today.year, today.month);
    final alerts = <BudgetAlert>[];
    for (final s in statuses) {
      if (!counts(saved, s.budget)) continue;
      final before = s.spent -
          saved.amount +
          (previous != null && counts(previous, s.budget) ? previous.amount : 0);
      final level = crossedLevel(before, s.spent, s.budget.amount);
      if (level != null) alerts.add(BudgetAlert(s, level));
    }
    return alerts;
  }
}
