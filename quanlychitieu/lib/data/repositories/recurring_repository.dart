import '../database/app_database.dart';
import '../models/recurring_transaction.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/recurrence.dart';

class RecurringRepository {
  final _db = AppDatabase();

  Future<List<RecurringTransaction>> getAll() async {
    final db = await _db.database;
    final rows = await db.rawQuery('''
      SELECT r.*, c.name AS cat_name, c.icon AS cat_icon, c.color AS cat_color,
             w.name AS wallet_name
      FROM recurring_transactions r
      LEFT JOIN categories c ON c.id = r.category_id
      LEFT JOIN wallets w ON w.id = r.wallet_id
      ORDER BY r.is_active DESC, r.next_date, r.id
    ''');
    return rows.map(RecurringTransaction.fromMap).toList();
  }

  /// Thêm mẫu; `next_date` luôn tính từ lịch, bỏ qua giá trị truyền vào.
  Future<int> insert(RecurringTransaction r) async {
    final db = await _db.database;
    final next = firstOccurrence(DateTime.parse(r.startDate), r.frequency, r.dayOfPeriod);
    final map = r.toMap()
      ..remove('id')
      ..['next_date'] = toIso(next);
    return db.insert('recurring_transactions', map);
  }

  /// Sửa mẫu. Đổi lịch (tần suất / ngày / ngày bắt đầu) thì tính lại `next_date` từ
  /// max(ngày bắt đầu, [today]) để không phát sinh lại các kỳ đã qua (từ ngày mai nếu kỳ hôm nay
  /// đã được xử lý); ngược lại giữ nguyên.
  Future<void> update(RecurringTransaction r, {DateTime? today}) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      final rows = await txn
          .query('recurring_transactions', where: 'id = ?', whereArgs: [r.id]);
      if (rows.isEmpty) return;
      final old = RecurringTransaction.fromMap(rows.first);
      final scheduleChanged = old.frequency != r.frequency ||
          old.dayOfPeriod != r.dayOfPeriod ||
          old.startDate != r.startDate;
      final map = r.toMap()
        ..['created_at'] = old.createdAt
        ..['next_date'] = old.nextDate;
      if (scheduleChanged) {
        final now = today ?? DateTime.now();
        final todayDate = DateTime(now.year, now.month, now.day);
        final start = DateTime.parse(r.startDate);
        // next_date cũ đã qua hôm nay = kỳ hôm nay (nếu có) đã được tạo → tính từ ngày mai
        // để không tạo trùng.
        final todayDone = DateTime.parse(old.nextDate).isAfter(todayDate);
        final earliest = todayDone
            ? DateTime(todayDate.year, todayDate.month, todayDate.day + 1)
            : todayDate;
        final from = start.isAfter(earliest) ? start : earliest;
        map['next_date'] = toIso(firstOccurrence(from, r.frequency, r.dayOfPeriod));
      }
      await txn.update('recurring_transactions', map, where: 'id = ?', whereArgs: [r.id]);
    });
  }

  /// Bật lại mẫu đã tạm dừng: các kỳ trong lúc tạm dừng không được bù, `next_date` nhảy tới
  /// lần đến hạn tiếp theo kể từ hôm nay.
  Future<void> setActive(int id, bool active, {DateTime? today}) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      final map = <String, Object?>{'is_active': active ? 1 : 0};
      if (active) {
        final rows =
            await txn.query('recurring_transactions', where: 'id = ?', whereArgs: [id]);
        if (rows.isEmpty) return;
        final r = RecurringTransaction.fromMap(rows.first);
        final now = today ?? DateTime.now();
        final todayDate = DateTime(now.year, now.month, now.day);
        if (DateTime.parse(r.nextDate).isBefore(todayDate)) {
          map['next_date'] = toIso(firstOccurrence(todayDate, r.frequency, r.dayOfPeriod));
        }
      }
      await txn.update('recurring_transactions', map, where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> delete(int id) async {
    final db = await _db.database;
    await db.delete('recurring_transactions', where: 'id = ?', whereArgs: [id]);
  }
}
