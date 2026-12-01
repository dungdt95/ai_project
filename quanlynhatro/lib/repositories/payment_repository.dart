import 'package:sqflite/sqflite.dart';

import '../database/database_helper.dart';
import '../models/invoice.dart';
import '../models/payment.dart';

/// Thu tiền. Bảng `payments` là nguồn sự thật; mọi thay đổi đi qua các hàm
/// ở đây để `invoices.is_paid`/`paid_date` luôn được đồng bộ trong 1 transaction.
class PaymentRepository {
  /// SELECT hóa đơn kèm cột ảo `paid_amount`. Thêm WHERE/ORDER phía sau.
  static const String invoiceSelect =
      'SELECT i.*, COALESCE((SELECT SUM(p.amount) FROM payments p '
      'WHERE p.invoice_id = i.id), 0) AS paid_amount FROM invoices i';

  Future<List<Payment>> listByInvoice(int invoiceId) async {
    final db = await DatabaseHelper.instance.db;
    final rows = await db.query('payments',
        where: 'invoice_id = ?',
        whereArgs: [invoiceId],
        orderBy: 'paid_at ASC, id ASC');
    return rows.map(Payment.fromMap).toList();
  }

  Future<int> sumByInvoice(int invoiceId) async {
    final db = await DatabaseHelper.instance.db;
    return sumByInvoiceIn(db, invoiceId);
  }

  /// Tổng đã thu của nhiều hóa đơn: invoiceId -> số tiền (thiếu key = 0).
  Future<Map<int, int>> sumByInvoices(List<int> invoiceIds) async {
    if (invoiceIds.isEmpty) return {};
    final db = await DatabaseHelper.instance.db;
    final ph = invoiceIds.map((_) => '?').join(',');
    final rows = await db.rawQuery(
      'SELECT invoice_id, SUM(amount) AS s FROM payments '
      'WHERE invoice_id IN ($ph) GROUP BY invoice_id',
      invoiceIds,
    );
    return {
      for (final r in rows)
        r['invoice_id'] as int: (r['s'] as num?)?.toInt() ?? 0
    };
  }

  /// Các payment có `paid_at` trong tháng [month]/[year], của các phòng
  /// trong [roomIds] (null = mọi phòng). Dùng cho "Thực thu" của báo cáo.
  Future<List<Payment>> listPaidInMonth(int month, int year,
      {List<int>? roomIds}) async {
    if (roomIds != null && roomIds.isEmpty) return [];
    final db = await DatabaseHelper.instance.db;
    final start = DateTime(year, month);
    final end = DateTime(year, month + 1);
    final args = <Object?>[start.toIso8601String(), end.toIso8601String()];
    var roomFilter = '';
    if (roomIds != null) {
      roomFilter = ' AND i.room_id IN (${roomIds.map((_) => '?').join(',')})';
      args.addAll(roomIds);
    }
    final rows = await db.rawQuery(
      'SELECT p.* FROM payments p JOIN invoices i ON i.id = p.invoice_id '
      'WHERE p.paid_at >= ? AND p.paid_at < ?$roomFilter',
      args,
    );
    return rows.map(Payment.fromMap).toList();
  }

  /// Các ghi chú payment đã tồn tại trong [notes] (dùng chống ghi trùng khi
  /// đối khớp chuyển khoản: mỗi giao dịch ngân hàng có ghi chú riêng).
  Future<Set<String>> existingNotes(Iterable<String> notes) async {
    final list = notes.toSet().toList();
    if (list.isEmpty) return {};
    final db = await DatabaseHelper.instance.db;
    final ph = List.filled(list.length, '?').join(',');
    final rows = await db.rawQuery(
        'SELECT DISTINCT note FROM payments WHERE note IN ($ph)', list);
    return {for (final r in rows) r['note'] as String};
  }

  /// Ghi 1 lần thu rồi đồng bộ is_paid. Trả id payment.
  Future<int> add(Payment payment) async {
    final db = await DatabaseHelper.instance.db;
    return db.transaction((txn) async {
      final map = payment.toMap()..remove('id');
      final id = await txn.insert('payments', map);
      await syncInvoicePaidStatus(txn, payment.invoiceId);
      return id;
    });
  }

  /// Thu nhanh: ghi 1 payment bằng số còn thiếu (không làm gì nếu hết nợ).
  Future<void> markPaidQuick(int invoiceId,
      {String method = Payment.methodTransfer}) async {
    final db = await DatabaseHelper.instance.db;
    await db.transaction((txn) async {
      final inv = await loadInvoiceIn(txn, invoiceId);
      if (inv == null || inv.remaining <= 0) return;
      final map =
          Payment(invoiceId: invoiceId, amount: inv.remaining, method: method)
              .toMap()
            ..remove('id');
      await txn.insert('payments', map);
      await syncInvoicePaidStatus(txn, invoiceId);
    });
  }

  Future<void> deleteById(int paymentId) async {
    final db = await DatabaseHelper.instance.db;
    await db.transaction((txn) async {
      final rows = await txn.query('payments',
          columns: ['invoice_id'], where: 'id = ?', whereArgs: [paymentId]);
      if (rows.isEmpty) return;
      await txn.delete('payments', where: 'id = ?', whereArgs: [paymentId]);
      await syncInvoicePaidStatus(txn, rows.first['invoice_id'] as int);
    });
  }

  /// Xóa toàn bộ payments của hóa đơn (bỏ tick "đã thu").
  Future<void> deleteByInvoice(int invoiceId) async {
    final db = await DatabaseHelper.instance.db;
    await db.transaction((txn) async {
      await txn
          .delete('payments', where: 'invoice_id = ?', whereArgs: [invoiceId]);
      await syncInvoicePaidStatus(txn, invoiceId);
    });
  }

  /// Khôi phục đúng danh sách payments trước đó (Hoàn tác).
  Future<void> replaceAll(int invoiceId, List<Payment> payments) async {
    final db = await DatabaseHelper.instance.db;
    await db.transaction((txn) async {
      await txn
          .delete('payments', where: 'invoice_id = ?', whereArgs: [invoiceId]);
      for (final p in payments) {
        final map = p.toMap()
          ..remove('id')
          ..['invoice_id'] = invoiceId;
        await txn.insert('payments', map);
      }
      await syncInvoicePaidStatus(txn, invoiceId);
    });
  }

  // ---- Hàm dùng chung trong transaction ----

  static Future<int> sumByInvoiceIn(DatabaseExecutor db, int invoiceId) async {
    final r = await db.rawQuery(
        'SELECT COALESCE(SUM(amount),0) AS s FROM payments WHERE invoice_id = ?',
        [invoiceId]);
    return (r.first['s'] as num?)?.toInt() ?? 0;
  }

  /// Đọc hóa đơn kèm paidAmount (SUM payments).
  static Future<Invoice?> loadInvoiceIn(
      DatabaseExecutor db, int invoiceId) async {
    final rows =
        await db.rawQuery('$invoiceSelect WHERE i.id = ? LIMIT 1', [invoiceId]);
    if (rows.isEmpty) return null;
    return Invoice.fromMap(rows.first);
  }

  /// Hàm DUY NHẤT cập nhật `is_paid` + `paid_date` theo payments:
  /// is_paid = (đã thu >= phải trả); paid_date = lần thu gần nhất khi đã đủ.
  static Future<void> syncInvoicePaidStatus(
      DatabaseExecutor db, int invoiceId) async {
    final inv = await loadInvoiceIn(db, invoiceId);
    if (inv == null) return;
    final paid = inv.paidAmount;
    // Đồng nhất với Invoice.paymentStatus: amountDue <= 0 cũng là đã thu.
    final isPaid = inv.amountDue <= 0 || (paid > 0 && paid >= inv.amountDue);
    String? paidDate;
    if (isPaid) {
      final r = await db.rawQuery(
          'SELECT MAX(paid_at) AS m FROM payments WHERE invoice_id = ?',
          [invoiceId]);
      paidDate = r.first['m'] as String?;
    }
    await db.update(
      'invoices',
      {'is_paid': isPaid ? 1 : 0, 'paid_date': paidDate},
      where: 'id = ?',
      whereArgs: [invoiceId],
    );
  }
}
