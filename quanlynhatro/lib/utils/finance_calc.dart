// Tính thu – chi, lợi nhuận và đối chiếu điện/nước (thuần Dart).

import '../models/expense.dart';
import '../models/invoice.dart';

/// Tổng chi của danh sách chi phí.
int totalExpense(Iterable<Expense> expenses) =>
    expenses.fold<int>(0, (s, e) => s + e.amount);

/// Tổng chi theo hạng mục (chỉ có key của hạng mục có chi phí).
Map<String, int> totalByCategory(Iterable<Expense> expenses) {
  final out = <String, int>{};
  for (final e in expenses) {
    out[e.category] = (out[e.category] ?? 0) + e.amount;
  }
  return out;
}

/// Lợi nhuận ròng = Thực thu − Tổng chi (có thể âm).
int netProfit({required int collected, required int totalExpense}) =>
    collected - totalExpense;

/// Ngưỡng hao hụt bị cảnh báo (%).
const double kLossWarnPercent = 10;

/// Kết quả đối chiếu 1 loại (điện hoặc nước) trong tháng.
class MeterReconcile {
  /// Σ tiêu thụ ghi trên hóa đơn các phòng (kWh hoặc m³).
  final int roomsUsed;

  /// Σ `meter_used` trên hóa đơn nhà nước của các chi phí điện/nước tổng.
  final int billUsed;

  const MeterReconcile({required this.roomsUsed, required this.billUsed});

  /// Chênh lệch = hóa đơn nhà nước − Σ các phòng (dương = hao hụt).
  int get diff => billUsed - roomsUsed;

  /// % hao hụt so với số trên hóa đơn nhà nước (âm = phòng dùng nhiều hơn).
  double get lossPercent => billUsed <= 0 ? 0 : diff * 100 / billUsed;

  /// Hao hụt vượt ngưỡng 10%.
  bool get isWarning => lossPercent > kLossWarnPercent;
}

/// Đối chiếu điện: Σ elecUsed của [invoices] vs Σ meter_used của chi phí
/// điện tổng. Trả null khi không có chi phí nào ghi meter_used > 0.
MeterReconcile? reconcileElectric(
        List<Invoice> invoices, List<Expense> expenses) =>
    _reconcile(invoices.fold<int>(0, (s, i) => s + i.elecUsed), expenses,
        ExpenseCategory.electricTotal);

/// Đối chiếu nước (xem [reconcileElectric]).
MeterReconcile? reconcileWater(
        List<Invoice> invoices, List<Expense> expenses) =>
    _reconcile(invoices.fold<int>(0, (s, i) => s + i.waterUsed), expenses,
        ExpenseCategory.waterTotal);

MeterReconcile? _reconcile(
    int roomsUsed, List<Expense> expenses, String category) {
  var bill = 0;
  for (final e in expenses) {
    if (e.category == category && (e.meterUsed ?? 0) > 0) bill += e.meterUsed!;
  }
  if (bill <= 0) return null;
  return MeterReconcile(roomsUsed: roomsUsed, billUsed: bill);
}
