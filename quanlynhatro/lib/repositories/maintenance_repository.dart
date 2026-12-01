import '../database/database_helper.dart';
import '../models/expense.dart';
import '../models/maintenance_log.dart';
import '../models/room.dart';

/// Sự cố / bảo trì của phòng, kèm liên kết (tùy chọn) tới khoản chi Sửa chữa.
class MaintenanceRepository {
  Future<List<MaintenanceLog>> listByRoom(int roomId) async {
    final db = await DatabaseHelper.instance.db;
    final rows = await db.query('maintenance_logs',
        where: 'room_id = ?',
        whereArgs: [roomId],
        orderBy: 'reported_at DESC, id DESC');
    return rows.map(MaintenanceLog.fromMap).toList();
  }

  Future<MaintenanceLog?> getById(int id) async {
    final db = await DatabaseHelper.instance.db;
    final rows = await db.query('maintenance_logs',
        where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : MaintenanceLog.fromMap(rows.first);
  }

  Future<int> insert(MaintenanceLog l) async {
    final db = await DatabaseHelper.instance.db;
    final map = l.toMap()..remove('id');
    return db.insert('maintenance_logs', map);
  }

  /// Lưu thay đổi. Nếu log đã liên kết khoản chi: đồng bộ lại khoản chi
  /// (số tiền, tiêu đề, ngày/tháng/năm) khi chi phí > 0; nếu khoản chi đã bị
  /// xóa ở nơi khác thì gỡ liên kết. Tất cả trong 1 transaction.
  Future<void> update(MaintenanceLog l, Room room) async {
    final db = await DatabaseHelper.instance.db;
    await db.transaction((txn) async {
      var log = l;
      final eid = l.expenseId;
      if (eid != null) {
        final rows = await txn
            .query('expenses', where: 'id = ?', whereArgs: [eid], limit: 1);
        if (rows.isEmpty) {
          log = l.copyWith(clearExpenseId: true);
        } else if (l.cost > 0) {
          final old = Expense.fromMap(rows.first);
          final when = l.resolvedAt ?? old.expenseDate ?? DateTime.now();
          final synced = old.copyWith(
            amount: l.cost,
            title: expenseTitle(room, l),
            expenseDate: when,
            month: when.month,
            year: when.year,
          );
          await txn.update('expenses', synced.toMap(),
              where: 'id = ?', whereArgs: [eid]);
        } else {
          // Chi phí về 0 (vd bảo hành) → khoản chi liên kết không còn đúng:
          // xóa và gỡ liên kết, tránh báo cáo vẫn tính tiền sửa chữa cũ.
          await txn.delete('expenses', where: 'id = ?', whereArgs: [eid]);
          log = l.copyWith(clearExpenseId: true);
        }
      }
      await txn.update('maintenance_logs', log.toMap(),
          where: 'id = ?', whereArgs: [l.id]);
    });
  }

  /// Tạo khoản chi Sửa chữa từ log đã xong và lưu `expense_id` vào log.
  /// Trả id khoản chi, hoặc null nếu log chưa lưu / đã có khoản chi / chi
  /// phí <= 0.
  Future<int?> createExpenseFor(MaintenanceLog l, Room room) async {
    if (l.id == null || l.expenseId != null || l.cost <= 0) return null;
    final db = await DatabaseHelper.instance.db;
    return db.transaction((txn) async {
      final when = l.resolvedAt ?? DateTime.now();
      final expense = Expense(
        locationId: room.locationId,
        month: when.month,
        year: when.year,
        category: ExpenseCategory.repair,
        title: expenseTitle(room, l),
        amount: l.cost,
        expenseDate: when,
      );
      final map = expense.toMap()..remove('id');
      final eid = await txn.insert('expenses', map);
      await txn.update('maintenance_logs', {'expense_id': eid},
          where: 'id = ?', whereArgs: [l.id]);
      return eid;
    });
  }

  /// Xóa log; [deleteExpense] = true thì xóa luôn khoản chi liên kết.
  Future<void> delete(int id, {bool deleteExpense = false}) async {
    final db = await DatabaseHelper.instance.db;
    await db.transaction((txn) async {
      if (deleteExpense) {
        final rows = await txn.query('maintenance_logs',
            columns: ['expense_id'], where: 'id = ?', whereArgs: [id]);
        final eid =
            rows.isEmpty ? null : (rows.first['expense_id'] as num?)?.toInt();
        if (eid != null) {
          await txn.delete('expenses', where: 'id = ?', whereArgs: [eid]);
        }
      }
      await txn.delete('maintenance_logs', where: 'id = ?', whereArgs: [id]);
    });
  }

  static String expenseTitle(Room room, MaintenanceLog l) =>
      'Sửa chữa phòng ${room.roomNumber}: ${l.title}';
}
