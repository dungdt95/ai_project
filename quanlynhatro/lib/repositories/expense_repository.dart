import '../database/database_helper.dart';
import '../models/expense.dart';
import '../services/media_store.dart';

/// Chi phí của địa điểm theo tháng.
class ExpenseRepository {
  Future<List<Expense>> listByLocationMonth(
      int locationId, int month, int year) async {
    final db = await DatabaseHelper.instance.db;
    final rows = await db.query('expenses',
        where: 'location_id = ? AND month = ? AND year = ?',
        whereArgs: [locationId, month, year],
        orderBy: 'expense_date DESC, id DESC');
    return rows.map(Expense.fromMap).toList();
  }

  /// Chi phí của mọi địa điểm trong tháng (tab Tổng hợp).
  Future<List<Expense>> listByMonth(int month, int year) async {
    final db = await DatabaseHelper.instance.db;
    final rows = await db.query('expenses',
        where: 'month = ? AND year = ?',
        whereArgs: [month, year],
        orderBy: 'expense_date DESC, id DESC');
    return rows.map(Expense.fromMap).toList();
  }

  Future<Expense?> getById(int id) async {
    final db = await DatabaseHelper.instance.db;
    final rows =
        await db.query('expenses', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Expense.fromMap(rows.first);
  }

  Future<int> insert(Expense e) async {
    final db = await DatabaseHelper.instance.db;
    final map = e.toMap()..remove('id');
    return db.insert('expenses', map);
  }

  Future<int> update(Expense e) async {
    final db = await DatabaseHelper.instance.db;
    return db.update('expenses', e.toMap(),
        where: 'id = ?', whereArgs: [e.id]);
  }

  /// Xóa chi phí và (best-effort) file ảnh biên lai.
  Future<void> delete(int id) async {
    final e = await getById(id);
    final db = await DatabaseHelper.instance.db;
    await db.delete('expenses', where: 'id = ?', whereArgs: [id]);
    final path = e?.receiptImagePath;
    if (path != null) await MediaStore.instance.delete(path);
  }
}
