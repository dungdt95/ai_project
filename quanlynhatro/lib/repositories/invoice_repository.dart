import 'package:sqflite/sqflite.dart';

import '../database/database_helper.dart';
import '../models/invoice.dart';
import 'payment_repository.dart';

/// Hóa đơn. Mọi hàm đọc đều nạp kèm `paidAmount` (SUM payments).
class InvoiceRepository {
  static const String _select = PaymentRepository.invoiceSelect;

  Future<List<Invoice>> getAll() async {
    final db = await DatabaseHelper.instance.db;
    final rows =
        await db.rawQuery('$_select ORDER BY i.year DESC, i.month DESC');
    return rows.map(Invoice.fromMap).toList();
  }

  Future<Invoice?> getById(int id) async {
    final db = await DatabaseHelper.instance.db;
    return PaymentRepository.loadInvoiceIn(db, id);
  }

  Future<List<Invoice>> getByMonth(int month, int year) async {
    final db = await DatabaseHelper.instance.db;
    final rows = await db.rawQuery(
      '$_select WHERE i.month = ? AND i.year = ? ORDER BY i.room_id ASC',
      [month, year],
    );
    return rows.map(Invoice.fromMap).toList();
  }

  Future<List<Invoice>> getByMonthAndRooms(
      int month, int year, List<int> roomIds) async {
    if (roomIds.isEmpty) return [];
    final db = await DatabaseHelper.instance.db;
    final placeholders = roomIds.map((_) => '?').join(',');
    final rows = await db.rawQuery(
      '$_select WHERE i.month = ? AND i.year = ? AND i.room_id IN ($placeholders) '
      'ORDER BY i.room_id ASC',
      [month, year, ...roomIds],
    );
    return rows.map(Invoice.fromMap).toList();
  }

  /// Hóa đơn của các phòng trong [roomIds] từ đầu đến hết tháng [month]/[year]
  /// (kỳ cũ nhất trước). Dùng cho đối khớp chuyển khoản.
  Future<List<Invoice>> getUpToMonthByRooms(
      int month, int year, List<int> roomIds) async {
    if (roomIds.isEmpty) return [];
    final db = await DatabaseHelper.instance.db;
    final placeholders = roomIds.map((_) => '?').join(',');
    final rows = await db.rawQuery(
      '$_select WHERE i.room_id IN ($placeholders) '
      'AND (i.year < ? OR (i.year = ? AND i.month <= ?)) '
      'ORDER BY i.year ASC, i.month ASC, i.room_id ASC',
      [...roomIds, year, year, month],
    );
    return rows.map(Invoice.fromMap).toList();
  }

  Future<List<Invoice>> getByRoom(int roomId) async {
    final db = await DatabaseHelper.instance.db;
    final rows = await db.rawQuery(
      '$_select WHERE i.room_id = ? ORDER BY i.year DESC, i.month DESC',
      [roomId],
    );
    return rows.map(Invoice.fromMap).toList();
  }

  Future<Invoice?> getByRoomAndMonth(int roomId, int month, int year) async {
    final db = await DatabaseHelper.instance.db;
    final rows = await db.rawQuery(
      '$_select WHERE i.room_id = ? AND i.month = ? AND i.year = ? LIMIT 1',
      [roomId, month, year],
    );
    if (rows.isEmpty) return null;
    return Invoice.fromMap(rows.first);
  }

  Future<Invoice?> getPreviousInvoice(int roomId, int month, int year) async {
    final db = await DatabaseHelper.instance.db;
    final rows = await db.rawQuery(
      '$_select WHERE i.room_id = ? AND (i.year < ? OR (i.year = ? AND i.month < ?)) '
      'ORDER BY i.year DESC, i.month DESC LIMIT 1',
      [roomId, year, year, month],
    );
    if (rows.isEmpty) return null;
    return Invoice.fromMap(rows.first);
  }

  /// Hóa đơn trước của phòng còn nợ (remaining > 0) và chưa kết chuyển;
  /// null nếu không có -> dùng để gợi ý cộng nợ cũ khi tạo HĐ mới.
  Future<Invoice?> getCarryCandidate(int roomId, int month, int year) async {
    final prev = await getPreviousInvoice(roomId, month, year);
    if (prev == null || prev.debtCarriedTo != null || prev.remaining <= 0) {
      return null;
    }
    return prev;
  }

  Future<int> insert(Invoice invoice) => insertWithCarry(invoice, null);

  /// Tạo HĐ mới và (nếu [carryFromInvoiceId] còn nợ, chưa kết chuyển) kết
  /// chuyển nợ vào đó, tất cả trong 1 transaction:
  /// HĐ mới `prev_debt` = remaining của HĐ cũ; HĐ cũ `debt_carried_to` = id mới.
  Future<int> insertWithCarry(Invoice invoice, int? carryFromInvoiceId) async {
    final db = await DatabaseHelper.instance.db;
    return db.transaction((txn) async {
      var toInsert = invoice;
      Invoice? old;
      if (carryFromInvoiceId != null) {
        old = await PaymentRepository.loadInvoiceIn(txn, carryFromInvoiceId);
        if (old != null && old.debtCarriedTo == null && old.remaining > 0) {
          toInsert = invoice.copyWith(prevDebt: old.remaining);
        } else {
          old = null;
        }
      }
      final map = toInsert.toMap()..remove('id');
      final id = await txn.insert('invoices', map);
      if (old != null) {
        await txn.update('invoices', {'debt_carried_to': id},
            where: 'id = ?', whereArgs: [old.id]);
      }
      await PaymentRepository.syncInvoicePaidStatus(txn, id);
      return id;
    });
  }

  Future<int> update(Invoice invoice) async {
    final db = await DatabaseHelper.instance.db;
    return db.transaction((txn) async {
      final n = await txn.update('invoices', invoice.toMap(),
          where: 'id = ?', whereArgs: [invoice.id]);
      // Tổng tiền có thể đổi -> đồng bộ lại is_paid theo payments.
      await PaymentRepository.syncInvoicePaidStatus(txn, invoice.id!);
      return n;
    });
  }

  /// Xóa HĐ + payments của nó; gỡ `debt_carried_to` của HĐ cũ đang trỏ tới
  /// (HĐ cũ lại "mở" và còn nợ như trước).
  Future<void> delete(int id) async {
    final db = await DatabaseHelper.instance.db;
    await db.transaction((txn) => deleteIn(txn, id));
  }

  /// Xóa cascade 1 HĐ trong transaction có sẵn.
  static Future<void> deleteIn(DatabaseExecutor txn, int id) async {
    await txn.delete('payments', where: 'invoice_id = ?', whereArgs: [id]);
    await txn.update('invoices', {'debt_carried_to': null},
        where: 'debt_carried_to = ?', whereArgs: [id]);
    await txn.delete('invoices', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, dynamic>>> getAvailableMonths() async {
    final db = await DatabaseHelper.instance.db;
    return db.rawQuery(
      'SELECT DISTINCT year, month FROM invoices ORDER BY year DESC, month DESC',
    );
  }
}
