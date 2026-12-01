// Tính toán quyết toán trả phòng (thuần Dart, không import Flutter).

import '../models/invoice.dart';
import 'format_utils.dart';

/// Số ngày của tháng chứa [d].
int daysInMonthOf(DateTime d) => DateTime(d.year, d.month + 1, 0).day;

/// Tiền theo tỷ lệ ngày: round(amount × days / daysInMonth) làm tròn đến
/// nghìn (nửa nghìn làm tròn lên). days >= daysInMonth -> nguyên [amount];
/// days <= 0 -> 0.
int prorateByDays(int amount, int days, int daysInMonth) {
  if (amount <= 0 || days <= 0 || daysInMonth <= 0) return 0;
  if (days >= daysInMonth) return amount;
  final num = amount * days;
  final den = daysInMonth * 1000;
  return ((2 * num + den) ~/ (2 * den)) * 1000;
}

/// Gợi ý số ngày ở trong tháng cuối: từ ngày 1 (hoặc ngày bắt đầu HĐ nếu HĐ
/// bắt đầu cùng tháng với ngày trả) đến hết ngày trả phòng, tính cả hai đầu.
int suggestStayDays(DateTime moveOut, DateTime? contractStart) {
  var from = 1;
  if (contractStart != null &&
      contractStart.year == moveOut.year &&
      contractStart.month == moveOut.month) {
    from = contractStart.day;
  }
  final d = moveOut.day - from + 1;
  return d < 1 ? 1 : d;
}

/// Một dòng khấu trừ (hư hỏng, vệ sinh...).
class DeductionItem {
  final String reason;
  final int amount;
  const DeductionItem(this.reason, this.amount);
}

int sumDeductions(Iterable<DeductionItem> items) =>
    items.fold<int>(0, (s, d) => s + (d.amount > 0 ? d.amount : 0));

String _fmtDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// Các HĐ còn nợ cần tất toán khi trả phòng: needsPayment (không tính HĐ đã
/// kết chuyển), của khách [tenantId] (hoặc HĐ không gắn khách), trừ HĐ của
/// tháng cuối [finalMonth]/[finalYear]. Kỳ cũ nhất trước.
List<Invoice> oldDebtInvoices(
  List<Invoice> roomInvoices, {
  required int tenantId,
  required int finalMonth,
  required int finalYear,
}) {
  final list = roomInvoices
      .where((i) =>
          i.needsPayment &&
          (i.tenantId == null || i.tenantId == tenantId) &&
          !(i.month == finalMonth && i.year == finalYear))
      .toList()
    ..sort((a, b) => a.year != b.year
        ? a.year.compareTo(b.year)
        : a.month.compareTo(b.month));
  return list;
}

int sumRemaining(Iterable<Invoice> invoices) =>
    invoices.fold<int>(0, (s, i) => s + i.remaining);

/// Dữ liệu nhập để dựng HĐ cuối tháng trả phòng.
class FinalInvoiceInput {
  final int roomId;
  final int tenantId;
  final DateTime moveOut;
  final int rentFee;
  final int internetFee;
  final int elevatorFee;
  final int washingFee;
  final int elecOld;
  final int elecNew;
  final int elecUnitPrice;
  final int waterOld;
  final int waterNew;
  final int waterUnitPrice;
  final List<DeductionItem> deductions;

  /// HĐ đã có của tháng trả phòng (null = tạo mới).
  final Invoice? existing;

  const FinalInvoiceInput({
    required this.roomId,
    required this.tenantId,
    required this.moveOut,
    required this.rentFee,
    this.internetFee = 0,
    this.elevatorFee = 0,
    this.washingFee = 0,
    required this.elecOld,
    required this.elecNew,
    required this.elecUnitPrice,
    required this.waterOld,
    required this.waterNew,
    required this.waterUnitPrice,
    this.deductions = const [],
    this.existing,
  });
}

/// Dựng HĐ cuối tháng trả phòng. Nếu đã có HĐ của tháng đó thì cập nhật nó
/// (giữ id, nợ cũ kết chuyển, khoản phụ phí đã có; payments không đổi);
/// khấu trừ cộng vào `extraFee` + ghi lý do vào `extraFeeNote`.
Invoice buildFinalInvoice(FinalInvoiceInput i) {
  final ded = sumDeductions(i.deductions);
  final dedNote = i.deductions
      .where((d) => d.amount > 0)
      .map((d) =>
          '${d.reason.trim().isEmpty ? 'Khấu trừ' : d.reason.trim()} '
          '(${FormatUtils.money(d.amount)}đ)')
      .join('; ');
  final stamp = 'Quyết toán trả phòng ${_fmtDate(i.moveOut)}';
  final ex = i.existing;
  if (ex != null) {
    final notes = (ex.notes ?? '').trim();
    final exNote = (ex.extraFeeNote ?? '').trim();
    final note = [exNote, if (dedNote.isNotEmpty) 'Khấu trừ: $dedNote']
        .where((s) => s.isNotEmpty)
        .join('; ');
    return ex.copyWith(
      rentFee: i.rentFee,
      internetFee: i.internetFee,
      elevatorFee: i.elevatorFee,
      washingFee: i.washingFee,
      elecOld: i.elecOld,
      elecNew: i.elecNew,
      waterOld: i.waterOld,
      waterNew: i.waterNew,
      extraFee: ex.extraFee + ded,
      extraFeeNote: note.isEmpty ? null : note,
      clearExtraFeeNote: note.isEmpty,
      notes: notes.isEmpty ? stamp : '$notes\n$stamp',
    );
  }
  return Invoice(
    roomId: i.roomId,
    tenantId: i.tenantId,
    month: i.moveOut.month,
    year: i.moveOut.year,
    rentFee: i.rentFee,
    internetFee: i.internetFee,
    elevatorFee: i.elevatorFee,
    washingFee: i.washingFee,
    elecOld: i.elecOld,
    elecNew: i.elecNew,
    elecUnitPrice: i.elecUnitPrice,
    waterOld: i.waterOld,
    waterNew: i.waterNew,
    waterUnitPrice: i.waterUnitPrice,
    extraFee: ded,
    extraFeeNote: dedNote.isEmpty ? null : 'Khấu trừ: $dedNote',
    notes: stamp,
  );
}

/// Phân bổ [budget] lần lượt vào các khoản [remainings] (theo thứ tự), mỗi
/// khoản tối đa bằng số còn thiếu. Trả số tiền phân bổ cho từng khoản.
List<int> allocateInOrder(List<int> remainings, int budget) {
  var left = budget < 0 ? 0 : budget;
  final out = <int>[];
  for (final r in remainings) {
    final take = r <= 0 ? 0 : (r < left ? r : left);
    out.add(take);
    left -= take;
  }
  return out;
}

/// Kết quả quyết toán.
class CheckoutSettlement {
  /// Tổng HĐ cuối (đã gồm khấu trừ), chưa gồm nợ kết chuyển/đã thu trước đó.
  final int finalTotal;

  /// Phần HĐ cuối khách còn phải trả = finalTotal + prevDebt − đã thu.
  final int finalDue;

  /// Nợ cũ các HĐ khác.
  final int oldDebt;

  /// Tổng khách phải trả = finalDue + oldDebt.
  final int totalOwed;

  final int deposit;

  /// Tiền cọc dùng để trừ nợ = min(cọc, totalOwed).
  final int depositUsed;

  /// Hoàn lại khách = cọc − depositUsed.
  final int refund;

  /// Khách cần đóng thêm = totalOwed − depositUsed.
  final int extraToPay;

  const CheckoutSettlement({
    required this.finalTotal,
    required this.finalDue,
    required this.oldDebt,
    required this.totalOwed,
    required this.deposit,
    required this.depositUsed,
    required this.refund,
    required this.extraToPay,
  });
}

/// Tính kết quả: tổng khách phải trả = HĐ cuối (gồm khấu trừ) + nợ cũ;
/// so với tiền cọc -> hoàn lại hoặc đóng thêm. Tiền cọc KHÔNG là doanh thu.
CheckoutSettlement calcSettlement({
  required Invoice finalInvoice,
  required int oldDebt,
  required int deposit,
}) {
  final rawDue = finalInvoice.amountDue - finalInvoice.paidAmount;
  final finalDue = rawDue < 0 ? 0 : rawDue;
  final debt = oldDebt < 0 ? 0 : oldDebt;
  final owed = finalDue + debt;
  final dep = deposit < 0 ? 0 : deposit;
  final used = dep < owed ? dep : owed;
  return CheckoutSettlement(
    finalTotal: finalInvoice.total,
    finalDue: finalDue,
    oldDebt: debt,
    totalOwed: owed,
    deposit: dep,
    depositUsed: used,
    refund: dep - used,
    extraToPay: owed - used,
  );
}

/// Một dòng chi tiết trên phiếu quyết toán.
class ReceiptLine {
  final String label;
  final int amount; // đồng; khoản được trừ để dương và [isCredit] = true
  final bool isCredit;
  const ReceiptLine(this.label, this.amount, {this.isCredit = false});
}

/// Các dòng chi tiết của phiếu từ HĐ cuối + nợ cũ (bỏ dòng 0đ).
List<ReceiptLine> buildReceiptLines(
  Invoice inv,
  List<DeductionItem> deductions,
  int oldDebt,
) {
  final lines = <ReceiptLine>[
    ReceiptLine('Tiền phòng', inv.rentFee),
    ReceiptLine('Internet', inv.internetFee),
    ReceiptLine('Thang máy, vệ sinh', inv.elevatorFee),
    ReceiptLine('Máy giặt', inv.washingFee),
    ReceiptLine(
        'Điện (${inv.elecUsed} kWh × ${FormatUtils.money(inv.elecUnitPrice)}đ)',
        inv.elecFee),
    ReceiptLine(
        'Nước (${inv.waterUsed} m³ × ${FormatUtils.money(inv.waterUnitPrice)}đ)',
        inv.waterFee),
  ].where((l) => l.amount != 0).toList();
  // Phụ phí đã có sẵn trên HĐ (nếu HĐ tháng đó đã tồn tại) = extraFee − khấu trừ.
  final ded = sumDeductions(deductions);
  final otherExtra = inv.extraFee - ded;
  if (otherExtra != 0) {
    lines.add(ReceiptLine('Phụ phí / giảm trừ khác', otherExtra));
  }
  for (final d in deductions.where((d) => d.amount > 0)) {
    final reason = d.reason.trim().isEmpty ? 'Hư hỏng/vệ sinh' : d.reason.trim();
    lines.add(ReceiptLine('Khấu trừ: $reason', d.amount));
  }
  if (inv.prevDebt > 0) {
    lines.add(ReceiptLine('Nợ cũ đã kết chuyển vào hóa đơn này', inv.prevDebt));
  }
  if (inv.paidAmount > 0) {
    lines.add(ReceiptLine('Đã thu trước trên hóa đơn này', inv.paidAmount,
        isCredit: true));
  }
  if (oldDebt > 0) lines.add(ReceiptLine('Nợ các tháng trước', oldDebt));
  return lines;
}
