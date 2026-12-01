import '../database/database_helper.dart';
import '../models/invoice.dart';
import '../models/payment.dart';
import '../utils/checkout_calc.dart';
import 'payment_repository.dart';

/// Lỗi nghiệp vụ khi quyết toán (message tiếng Việt, hiển thị được).
class CheckoutException implements Exception {
  final String message;
  CheckoutException(this.message);
  @override
  String toString() => message;
}

/// Kết quả đã ghi của một lần quyết toán.
class CheckoutOutcome {
  final int finalInvoiceId;
  final int depositUsed;
  final int refund;
  final int collectedNow;
  const CheckoutOutcome({
    required this.finalInvoiceId,
    required this.depositUsed,
    required this.refund,
    required this.collectedNow,
  });
}

/// Ghi quyết toán trả phòng trong MỘT transaction:
/// tạo/cập nhật HĐ cuối -> trừ tiền cọc vào các HĐ còn nợ (cũ nhất trước, HĐ
/// cuối sau cùng) -> (tuỳ chọn) ghi khoản khách đóng thêm -> khách trả phòng
/// (`is_current = 0`, `move_out_date`) -> phòng Trống nếu hết khách hiện tại.
/// Mọi số tiền đều được tính lại từ DB trong transaction (không tin số của UI).
class CheckoutRepository {
  static const String depositNote = 'Quyết toán trả phòng: trừ tiền cọc';
  static const String extraNote = 'Quyết toán trả phòng: khách đóng thêm';

  /// [finalInvoice]: HĐ cuối đã dựng (id null = tạo mới, id có = cập nhật HĐ
  /// của tháng trả phòng). [collectMethod] null = chưa thu phần khách đóng
  /// thêm; `Payment.methodCash`/`methodTransfer` = đã thu đủ ngay.
  Future<CheckoutOutcome> settle({
    required int tenantId,
    required DateTime moveOutDate,
    required Invoice finalInvoice,
    String? collectMethod,
  }) async {
    final db = await DatabaseHelper.instance.db;
    return db.transaction((txn) async {
      final tRows = await txn.query('tenants',
          where: 'id = ?', whereArgs: [tenantId], limit: 1);
      if (tRows.isEmpty) {
        throw CheckoutException('Không tìm thấy khách thuê này.');
      }
      final t = tRows.first;
      if ((t['is_current'] as num?)?.toInt() != 1) {
        throw CheckoutException(
            'Khách này không còn là khách hiện tại nên không thể quyết toán.');
      }
      final roomId = (t['room_id'] as num).toInt();
      final deposit = (t['deposit'] as num?)?.toInt() ?? 0;
      if (finalInvoice.roomId != roomId) {
        throw CheckoutException('Hóa đơn không thuộc phòng của khách này.');
      }

      // 1. HĐ cuối.
      final map = finalInvoice.toMap();
      int finalId;
      if (finalInvoice.id == null) {
        final dup = await txn.query('invoices',
            columns: ['id'],
            where: 'room_id = ? AND month = ? AND year = ?',
            whereArgs: [roomId, finalInvoice.month, finalInvoice.year],
            limit: 1);
        if (dup.isNotEmpty) {
          throw CheckoutException(
              'Tháng ${finalInvoice.month}/${finalInvoice.year} đã có hóa đơn. '
              'Hãy mở lại màn hình quyết toán.');
        }
        map.remove('id');
        finalId = await txn.insert('invoices', map);
      } else {
        finalId = finalInvoice.id!;
        await txn.update('invoices', map,
            where: 'id = ?', whereArgs: [finalId]);
      }
      await PaymentRepository.syncInvoicePaidStatus(txn, finalId);

      // 2. Danh sách HĐ còn nợ (cũ trước, HĐ cuối sau cùng), đọc từ DB.
      Future<List<Invoice>> loadDebts() async {
        final rows = await txn.rawQuery(
            '${PaymentRepository.invoiceSelect} WHERE i.room_id = ?',
            [roomId]);
        final all = rows.map(Invoice.fromMap).toList();
        final fin = all.firstWhere((i) => i.id == finalId);
        final olds = oldDebtInvoices(all,
            tenantId: tenantId,
            finalMonth: fin.month,
            finalYear: fin.year);
        return [...olds, if (fin.needsPayment) fin];
      }

      var debts = await loadDebts();
      final totalOwed = sumRemaining(debts);
      final depositUsed = deposit < totalOwed ? deposit : totalOwed;
      final now = DateTime.now();

      Future<void> payAll(List<int> amounts, String method, String note) async {
        for (var i = 0; i < debts.length; i++) {
          if (amounts[i] <= 0) continue;
          final p = Payment(
                  invoiceId: debts[i].id!,
                  amount: amounts[i],
                  method: method,
                  paidAt: now,
                  note: note)
              .toMap()
            ..remove('id');
          await txn.insert('payments', p);
          await PaymentRepository.syncInvoicePaidStatus(txn, debts[i].id!);
        }
      }

      // 3. Trừ tiền cọc.
      if (depositUsed > 0) {
        await payAll(
            allocateInOrder(debts.map((d) => d.remaining).toList(),
                depositUsed),
            Payment.methodDeposit,
            depositNote);
        debts = await loadDebts();
      }

      // 4. Khách đóng thêm (nếu đã thu ngay).
      var collected = 0;
      if (collectMethod != null) {
        collected = sumRemaining(debts);
        if (collected > 0) {
          await payAll(
              allocateInOrder(debts.map((d) => d.remaining).toList(),
                  collected),
              collectMethod,
              extraNote);
        }
      }

      // 5. Khách trả phòng + phòng Trống.
      await txn.update(
          'tenants',
          {
            'is_current': 0,
            'move_out_date': moveOutDate.toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [tenantId]);
      final others = await txn.query('tenants',
          columns: ['id'],
          where: 'room_id = ? AND is_current = 1',
          whereArgs: [roomId],
          limit: 1);
      if (others.isEmpty) {
        await txn.update('rooms', {'status': 'vacant'},
            where: 'id = ?', whereArgs: [roomId]);
      }

      return CheckoutOutcome(
        finalInvoiceId: finalId,
        depositUsed: depositUsed,
        refund: deposit - depositUsed,
        collectedNow: collected,
      );
    });
  }
}
