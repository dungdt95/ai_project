import 'package:sqflite/sqflite.dart' hide Transaction;
import '../core/utils/formatters.dart';
import '../core/utils/recurrence.dart';
import '../data/database/app_database.dart';
import '../data/models/recurring_transaction.dart';
import '../data/models/transaction.dart';
import '../data/models/wallet.dart';

class CollectResult {
  /// Số giao dịch đã tự tạo (mẫu `auto_create`).
  final int created;
  /// Các kỳ mẫu thủ công đang chờ xác nhận.
  final List<DueOccurrence> pending;
  const CollectResult(this.created, this.pending);
}

class RecurringService {
  /// Tối đa số kỳ xử lý/hiển thị cho một mẫu mỗi lần; phần còn lại xử lý ở lần chạy sau
  /// (không bỏ sót kỳ nào, chỉ tránh tạo hàng trăm giao dịch một lúc).
  static const maxPeriodsPerRun = 12;

  final _db = AppDatabase();

  /// Tạo giao dịch cho mọi mẫu tự động đã đến hạn và trả về các kỳ thủ công đang chờ.
  /// Mỗi mẫu được xử lý trong một transaction và đọc lại `next_date` bên trong nên gọi
  /// lặp (mở app, resume) không tạo trùng.
  Future<CollectResult> collectDue(DateTime today) async {
    final db = await _db.database;
    final todayIso = toIso(today);
    final due = await db.query('recurring_transactions',
        where: 'is_active = 1 AND auto_create = 1 AND next_date <= ?',
        whereArgs: [todayIso],
        columns: ['id']);
    var created = 0;
    for (final row in due) {
      created += await db.transaction((txn) => _runAuto(txn, row['id'] as int, todayIso));
    }
    return CollectResult(created, await pendingManual(today));
  }

  /// Các kỳ đến hạn của mẫu thủ công (chỉ đọc, không ghi DB).
  Future<List<DueOccurrence>> pendingManual(DateTime today) async {
    final db = await _db.database;
    final todayIso = toIso(today);
    final rows = await db.rawQuery('''
      SELECT r.*, c.name AS cat_name, c.icon AS cat_icon, c.color AS cat_color,
             w.name AS wallet_name
      FROM recurring_transactions r
      LEFT JOIN categories c ON c.id = r.category_id
      LEFT JOIN wallets w ON w.id = r.wallet_id
      WHERE r.is_active = 1 AND r.auto_create = 0 AND r.next_date <= ?
      ORDER BY r.next_date, r.id
    ''', [todayIso]);
    final result = <DueOccurrence>[];
    for (final row in rows) {
      final t = RecurringTransaction.fromMap(row);
      var date = DateTime.parse(t.nextDate);
      for (var i = 0; i < maxPeriodsPerRun && toIso(date).compareTo(todayIso) <= 0; i++) {
        result.add(DueOccurrence(t, toIso(date)));
        date = nextOccurrence(date, t.frequency, t.dayOfPeriod);
      }
    }
    return result;
  }

  /// Tạo giao dịch cho kỳ [o] và đẩy `next_date`. Trả false nếu kỳ này đã được xử lý
  /// (bấm hai lần / xử lý ở nơi khác) hoặc mẫu đã tắt/xóa.
  Future<bool> confirm(DueOccurrence o) => _advance(o, create: true);

  /// Bỏ qua kỳ [o]: chỉ đẩy `next_date`. Trả false nếu kỳ đã được xử lý.
  Future<bool> skip(DueOccurrence o) => _advance(o, create: false);

  Future<bool> _advance(DueOccurrence o, {required bool create}) async {
    final db = await _db.database;
    return db.transaction((txn) async {
      final rows = await txn
          .query('recurring_transactions', where: 'id = ?', whereArgs: [o.template.id]);
      if (rows.isEmpty) return false;
      final t = RecurringTransaction.fromMap(rows.first);
      if (!t.isActive || t.nextDate != o.dueDate) return false;
      if (create) await _insertTransaction(txn, t, o.dueDate);
      await _setNext(txn, t, o.dueDate);
      return true;
    });
  }

  Future<int> _runAuto(DatabaseExecutor txn, int id, String todayIso) async {
    final rows = await txn.query('recurring_transactions', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return 0;
    final t = RecurringTransaction.fromMap(rows.first);
    if (!t.isActive || !t.autoCreate) return 0;
    var count = 0;
    var next = t.nextDate;
    while (count < maxPeriodsPerRun && next.compareTo(todayIso) <= 0) {
      await _insertTransaction(txn, t, next);
      next = toIso(nextOccurrence(DateTime.parse(next), t.frequency, t.dayOfPeriod));
      count++;
    }
    if (count > 0) {
      await txn.update('recurring_transactions', {'next_date': next},
          where: 'id = ?', whereArgs: [id]);
    }
    return count;
  }

  Future<void> _setNext(DatabaseExecutor txn, RecurringTransaction t, String dueDate) async {
    final next = nextOccurrence(DateTime.parse(dueDate), t.frequency, t.dayOfPeriod);
    await txn.update('recurring_transactions', {'next_date': toIso(next)},
        where: 'id = ?', whereArgs: [t.id]);
  }

  /// Ví của mẫu, hoặc ví mặc định nếu mẫu không chỉ định. `payment_method` suy ra từ loại
  /// ví qua [Wallet.paymentMethod], cùng cách với màn thêm giao dịch.
  Future<void> _insertTransaction(
      DatabaseExecutor txn, RecurringTransaction t, String date) async {
    final walletRows = t.walletId != null
        ? await txn.query('wallets', where: 'id = ?', whereArgs: [t.walletId])
        : await txn.query('wallets', where: 'is_default = 1', limit: 1);
    final wallet = walletRows.isEmpty ? null : Wallet.fromMap(walletRows.first);
    final now = DateTime.now().toIso8601String();
    await txn.insert(
      'transactions',
      Transaction(
        type: t.type,
        amount: t.amount,
        categoryId: t.categoryId,
        date: date,
        note: t.note,
        paymentMethod: wallet?.paymentMethod,
        walletId: wallet?.id,
        createdAt: now,
        updatedAt: now,
      ).toMap(),
    );
  }
}
