// Tính số liệu báo cáo tháng (thuần Dart, không import Flutter).

import '../models/invoice.dart';
import '../models/payment.dart';

/// Số liệu thu tiền của 1 tháng.
class MonthReportSummary {
  /// Doanh thu = Σ `total` của HĐ trong tháng (KHÔNG cộng nợ cũ kết chuyển).
  final int revenue;

  /// Thực thu = Σ payments có `paid_at` trong tháng.
  final int collected;

  /// Còn nợ = Σ `remaining` (đã gồm nợ cũ) của HĐ trong tháng chưa kết chuyển.
  final int outstanding;

  const MonthReportSummary({
    required this.revenue,
    required this.collected,
    required this.outstanding,
  });
}

/// [invoices]: HĐ của tháng đang xem (trong phạm vi tab).
/// [payments]: payments của các phòng thuộc phạm vi tab; chỉ những khoản có
/// `paidAt` rơi vào [month]/[year] được cộng vào Thực thu.
MonthReportSummary calcMonthReport({
  required int month,
  required int year,
  required List<Invoice> invoices,
  required List<Payment> payments,
}) {
  final revenue = invoices.fold<int>(0, (s, i) => s + i.total);
  final collected = payments
      .where((p) => p.paidAt.year == year && p.paidAt.month == month)
      .fold<int>(0, (s, p) => s + p.amount);
  final outstanding = invoices
      .where((i) => i.debtCarriedTo == null)
      .fold<int>(0, (s, i) => s + i.remaining);
  return MonthReportSummary(
    revenue: revenue,
    collected: collected,
    outstanding: outstanding,
  );
}
