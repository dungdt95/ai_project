import '../models/expense.dart';
import '../models/payment.dart';
import '../providers/app_state.dart';
import '../utils/chart_calc.dart';
import '../utils/format_utils.dart';
import 'excel_export_service.dart';

/// Lấy dữ liệu từ DB cho xuất Excel và biểu đồ báo cáo.
class ReportDataLoader {
  /// Dữ liệu xuất Excel của 1 tháng ([month] != null) hoặc cả năm ([month] null).
  static Future<ExcelExportData> loadExportData(AppState app,
      {required int year, int? month}) async {
    final months = month != null ? [month] : List.generate(12, (i) => i + 1);

    final allInvoices = await app.invoiceRepo.getAll();
    final invoices = allInvoices
        .where((i) => i.year == year && (month == null || i.month == month))
        .toList();
    final payments = <Payment>[];
    final expenses = <Expense>[];
    for (final m in months) {
      payments.addAll(await app.paymentRepo.listPaidInMonth(m, year));
      expenses.addAll(await app.expenseRepo.listByMonth(m, year));
    }

    final rooms = await app.roomRepo.getAll();
    final locations = await app.locationRepo.getAll();
    final tenants = await app.tenantRepo.getAll();

    return ExcelExportData(
      periodLabel: month != null
          ? 'Tháng ${FormatUtils.monthYear(month, year)}'
          : 'Năm $year',
      invoices: invoices,
      payments: payments,
      expenses: expenses,
      rooms: {for (final r in rooms) r.id!: r},
      locationNames: {for (final l in locations) l.id!: l.name},
      tenantNames: {for (final t in tenants) t.id!: t.fullName},
      invoiceRoomIds: {for (final i in allInvoices) i.id!: i.roomId},
    );
  }

  /// Thu/Chi/Lợi nhuận 6 tháng tính đến [month]/[year].
  /// [locationId] null = tất cả địa điểm.
  static Future<List<MonthFinance>> loadMonthlyFinance(AppState app,
      {required int month, required int year, int? locationId}) async {
    final roomIds = locationId == null
        ? null
        : await app.roomRepo.getIdsByLocation(locationId);
    final payments = <Payment>[];
    final expenses = <Expense>[];
    for (final m in monthsEnding(month, year)) {
      payments.addAll(await app.paymentRepo
          .listPaidInMonth(m.month, m.year, roomIds: roomIds));
      expenses.addAll(locationId == null
          ? await app.expenseRepo.listByMonth(m.month, m.year)
          : await app.expenseRepo
              .listByLocationMonth(locationId, m.month, m.year));
    }
    return buildMonthlyFinance(
        endMonth: month, endYear: year, payments: payments, expenses: expenses);
  }

  /// Phòng có khách hiện tại: toàn hệ thống và theo địa điểm.
  static Future<({Occupancy overall, Map<int, Occupancy> byLocation})>
      loadOccupancy(AppState app) async {
    final rooms = await app.roomRepo.getAll();
    final current = await app.tenantRepo.getAll(currentOnly: true);
    final occupied = {for (final t in current) t.roomId};
    return (
      overall: calcOccupancy(rooms, occupied),
      byLocation: occupancyByLocation(rooms, occupied),
    );
  }
}
