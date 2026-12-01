import '../../models/payment.dart';
import '../../repositories/invoice_repository.dart';
import '../../repositories/payment_repository.dart';
import 'bank_reconcile_service.dart';

/// Ghi chú payment cho một giao dịch ngân hàng = "dấu vân tay" của giao dịch
/// (nội dung + thời gian + số tiền gốc). Dùng để nhận ra giao dịch ĐÃ ghi khi
/// người dùng quét lại cùng ảnh / ảnh chụp chồng → tránh ghi thu 2 lần.
String reconcileNote(BankTxn t) {
  final content = t.content.trim();
  final time = (t.time ?? '').trim();
  return 'Đối khớp CK: ${content.isEmpty ? '(không có nội dung)' : content}'
      '${time.isEmpty ? '' : ' | $time'} | ${t.amount}đ';
}

/// Loại các giao dịch đã được ghi thu ở lần đối khớp trước.
/// Trả (giao dịch còn lại, số giao dịch bị bỏ qua).
Future<(List<BankTxn>, int)> dropAlreadyRecorded(
    PaymentRepository paymentRepo, List<BankTxn> txns) async {
  final existing = await paymentRepo.existingNotes(txns.map(reconcileNote));
  final keep = [for (final t in txns) if (!existing.contains(reconcileNote(t))) t];
  return (keep, txns.length - keep.length);
}

/// Ghi thu cho các gợi ý đối khớp mà người dùng ĐÃ xác nhận. Chỉ gọi sau khi
/// người dùng bấm xác nhận; AI không bao giờ tự ghi.
///
/// Với mỗi gợi ý: đọc lại hóa đơn mới nhất; bỏ qua nếu hóa đơn đã hết nợ/đã
/// kết chuyển hoặc giao dịch đã được ghi trước đó; số ghi thu không vượt
/// phần còn thiếu. Trả số khoản đã ghi.
Future<int> applyReconcileSuggestions({
  required InvoiceRepository invoiceRepo,
  required PaymentRepository paymentRepo,
  required List<MatchSuggestion> selected,
  DateTime? now,
}) async {
  var written = 0;
  final recorded =
      await paymentRepo.existingNotes(selected.map((s) => reconcileNote(s.txn)));
  for (final s in selected) {
    final c = s.candidate;
    if (c == null) continue;
    final note = reconcileNote(s.txn);
    if (!recorded.add(note)) continue; // đã ghi trước đó / trùng trong lô
    final inv = await invoiceRepo.getById(c.invoiceId);
    if (inv == null || !inv.needsPayment) continue;
    final amount = s.txn.amount < inv.remaining ? s.txn.amount : inv.remaining;
    if (amount <= 0) continue;
    await paymentRepo.add(Payment(
      invoiceId: inv.id!,
      amount: amount,
      paidAt: now,
      method: Payment.methodTransfer,
      note: note,
    ));
    written++;
  }
  return written;
}
