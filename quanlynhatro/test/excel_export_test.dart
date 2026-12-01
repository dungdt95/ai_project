import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/database/database_helper.dart';
import 'package:quanlynhatro/models/expense.dart';
import 'package:quanlynhatro/models/invoice.dart';
import 'package:quanlynhatro/models/payment.dart';
import 'package:quanlynhatro/models/room.dart';
import 'package:quanlynhatro/models/tenant.dart';
import 'package:quanlynhatro/providers/app_state.dart';
import 'package:quanlynhatro/services/excel_export_service.dart';
import 'package:quanlynhatro/services/report_data_loader.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/test_db.dart';

/// Giá trị ô dạng số/chuỗi để so sánh.
Object? cv(Sheet s, int col, int row) {
  final v = s.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row))
      .value;
  if (v == null) return null;
  if (v is IntCellValue) return v.value;
  if (v is TextCellValue) return v.value.toString();
  return v.toString();
}

void main() {
  setUpAll(initFfi);

  group('buildReportExcel (hàm thuần)', () {
    final rooms = {
      1: Room(id: 1, locationId: 1, roomNumber: '101', baseRent: 2000000),
      2: Room(id: 2, locationId: 2, roomNumber: '201', baseRent: 3000000),
    };
    // HĐ 1: 2.000.000 + điện 50*4000 = 2.200.000, đã thu 1.000.000.
    final inv1 = Invoice(
        id: 1,
        roomId: 1,
        tenantId: 1,
        month: 11,
        year: 2026,
        rentFee: 2000000,
        elecOld: 10,
        elecNew: 60,
        elecUnitPrice: 4000,
        paidAmount: 1000000);
    // HĐ 2: 3.000.000 + nợ cũ 500.000 - giảm trừ 100.000, đã thu đủ.
    final inv2 = Invoice(
        id: 2,
        roomId: 2,
        tenantId: 2,
        month: 11,
        year: 2026,
        rentFee: 3000000,
        extraFee: -100000,
        prevDebt: 500000,
        paidAmount: 3400000);
    final data = ExcelExportData(
      periodLabel: 'Tháng 11/2026',
      invoices: [inv2, inv1],
      payments: [
        Payment(
            id: 1,
            invoiceId: 1,
            amount: 1000000,
            paidAt: DateTime(2026, 11, 5)),
        Payment(
            id: 2,
            invoiceId: 2,
            amount: 3400000,
            paidAt: DateTime(2026, 11, 6)),
      ],
      expenses: [
        Expense(
            id: 1,
            locationId: 1,
            month: 11,
            year: 2026,
            category: ExpenseCategory.repair,
            title: 'Sửa chữa phòng 101: Thay vòi',
            amount: 250000,
            expenseDate: DateTime(2026, 11, 3)),
        Expense(
            id: 2,
            locationId: 2,
            month: 11,
            year: 2026,
            category: ExpenseCategory.internet,
            title: 'Cước mạng',
            amount: 300000),
      ],
      rooms: rooms,
      locationNames: {1: 'Nhà Hoa Hồng', 2: 'Nhà Đường Láng'},
      tenantNames: {1: 'Nguyễn Văn A', 2: 'Trần Thị B'},
      invoiceRoomIds: {1: 1, 2: 2},
    );

    late Excel read;
    setUp(() => read = Excel.decodeBytes(buildReportExcel(data)));

    test('có đúng 3 sheet tên tiếng Việt, không còn Sheet1', () {
      expect(read.tables.keys.toList(),
          ['Tổng hợp', 'Theo địa điểm', 'Chi phí']);
    });

    test('sheet Tổng hợp: header, dòng dữ liệu, số là số, dòng tổng', () {
      final s = read['Tổng hợp'];
      expect(cv(s, 0, 0), 'BÁO CÁO TỔNG HỢP - Tháng 11/2026');
      expect(cv(s, 0, 2), 'STT');
      expect(cv(s, 1, 2), 'Địa điểm');
      expect(cv(s, 11, 2), 'Phụ phí / Giảm trừ');
      expect(cv(s, 17, 2), 'Trạng thái');
      // Sắp theo địa điểm: Hoa Hồng (HĐ1) trước.
      expect(cv(s, 1, 3), 'Nhà Hoa Hồng');
      expect(cv(s, 2, 3), '101');
      expect(cv(s, 3, 3), 'Nguyễn Văn A');
      expect(cv(s, 4, 3), '11/2026');
      expect(cv(s, 5, 3), 2000000); // số nguyên, không phải chuỗi
      expect(cv(s, 9, 3), 200000); // điện
      expect(cv(s, 12, 3), 2200000); // tổng tháng
      expect(cv(s, 15, 3), 1000000); // đã thu
      expect(cv(s, 16, 3), 1200000); // còn thiếu
      expect(cv(s, 17, 3), 'Thu một phần');
      // HĐ2: giảm trừ âm, nợ cũ, đã thu đủ.
      expect(cv(s, 1, 4), 'Nhà Đường Láng');
      expect(cv(s, 3, 4), 'Trần Thị B');
      expect(cv(s, 11, 4), -100000);
      expect(cv(s, 12, 4), 2900000);
      expect(cv(s, 13, 4), 500000);
      expect(cv(s, 14, 4), 3400000);
      expect(cv(s, 16, 4), 0);
      expect(cv(s, 17, 4), 'Đã thu');
      // Dòng tổng.
      expect(cv(s, 0, 5), 'TỔNG CỘNG');
      expect(cv(s, 5, 5), 5000000);
      expect(cv(s, 12, 5), 5100000);
      expect(cv(s, 15, 5), 4400000);
      expect(cv(s, 16, 5), 1200000);
    });

    test('sheet Theo địa điểm: doanh thu, thực thu, còn nợ, chi, lợi nhuận', () {
      final s = read['Theo địa điểm'];
      expect(cv(s, 1, 2), 'Địa điểm');
      expect(cv(s, 2, 2), 'Doanh thu');
      expect(cv(s, 6, 2), 'Lợi nhuận');
      expect(cv(s, 1, 3), 'Nhà Hoa Hồng');
      expect(cv(s, 2, 3), 2200000);
      expect(cv(s, 3, 3), 1000000);
      expect(cv(s, 4, 3), 1200000);
      expect(cv(s, 5, 3), 250000);
      expect(cv(s, 6, 3), 750000);
      expect(cv(s, 1, 4), 'Nhà Đường Láng');
      expect(cv(s, 2, 4), 2900000);
      expect(cv(s, 3, 4), 3400000);
      expect(cv(s, 5, 4), 300000);
      expect(cv(s, 6, 4), 3100000);
      expect(cv(s, 0, 5), 'TỔNG CỘNG');
      expect(cv(s, 2, 5), 5100000);
      expect(cv(s, 3, 5), 4400000);
      expect(cv(s, 5, 5), 550000);
      expect(cv(s, 6, 5), 3850000);
    });

    test('sheet Chi phí: từng khoản + dòng tổng', () {
      final s = read['Chi phí'];
      expect(cv(s, 4, 2), 'Hạng mục');
      expect(cv(s, 1, 3), 'Nhà Hoa Hồng');
      expect(cv(s, 3, 3), '03/11/2026');
      expect(cv(s, 4, 3), 'Sửa chữa');
      expect(cv(s, 5, 3), 'Sửa chữa phòng 101: Thay vòi');
      expect(cv(s, 6, 3), 250000);
      expect(cv(s, 4, 4), 'Internet');
      expect(cv(s, 6, 4), 300000);
      expect(cv(s, 0, 5), 'TỔNG CỘNG');
      expect(cv(s, 6, 5), 550000);
    });

    test('không có dữ liệu vẫn xuất được (chỉ header + dòng tổng 0)', () {
      final empty = Excel.decodeBytes(buildReportExcel(const ExcelExportData(
        periodLabel: 'Năm 2026',
        invoices: [],
        payments: [],
        expenses: [],
        rooms: {},
        locationNames: {},
        tenantNames: {},
        invoiceRoomIds: {},
      )));
      expect(cv(empty['Tổng hợp'], 0, 3), 'TỔNG CỘNG');
      expect(cv(empty['Tổng hợp'], 12, 3), 0);
      expect(cv(empty['Chi phí'], 6, 3), 0);
    });
  });

  group('ReportDataLoader + xuất từ DB thật', () {
    late Database db;
    late AppState app;

    setUp(() async {
      db = await DatabaseHelper.openWithFactory(
          databaseFactory, inMemoryDatabasePath);
      DatabaseHelper.instance.setDatabaseForTest(db);
      await db.insert('locations', {'name': 'Nhà A'});
      await db.insert('locations', {'name': 'Nhà B'});
      app = AppState();
      await app.loadAll();
    });

    tearDown(() async {
      DatabaseHelper.instance.setDatabaseForTest(null);
      await db.close();
    });

    Future<void> seed() async {
      final r1 = await app.roomRepo
          .insert(Room(locationId: 1, roomNumber: '101', baseRent: 2000000));
      final r2 = await app.roomRepo
          .insert(Room(locationId: 2, roomNumber: '201', baseRent: 3000000));
      final t1 = await app.checkInTenant(
          Tenant(roomId: r1, fullName: 'Lê Văn Đức', deposit: 0));
      final i1 = await app.invoiceRepo.insert(Invoice(
          roomId: r1, tenantId: t1, month: 11, year: 2026, rentFee: 2000000));
      final i0 = await app.invoiceRepo.insert(Invoice(
          roomId: r2, month: 3, year: 2026, rentFee: 3000000));
      await app.paymentRepo.add(Payment(
          invoiceId: i1, amount: 500000, paidAt: DateTime(2026, 11, 10)));
      // HĐ tháng 3 nhưng thu muộn vào tháng 11.
      await app.paymentRepo.add(Payment(
          invoiceId: i0, amount: 3000000, paidAt: DateTime(2026, 11, 12)));
      await app.expenseRepo.insert(Expense(
          locationId: 2,
          month: 11,
          year: 2026,
          category: ExpenseCategory.internet,
          title: 'Mạng',
          amount: 200000));
      await app.expenseRepo.insert(Expense(
          locationId: 2,
          month: 3,
          year: 2026,
          category: ExpenseCategory.other,
          title: 'Khác',
          amount: 100000));
    }

    test('theo tháng: chỉ HĐ/khoản thu/chi của tháng đó', () async {
      await seed();
      final d = await ReportDataLoader.loadExportData(app,
          year: 2026, month: 11);
      expect(d.periodLabel, 'Tháng 11/2026');
      expect(d.invoices.length, 1);
      expect(d.payments.length, 2);
      expect(d.expenses.length, 1);
      final x = Excel.decodeBytes(buildReportExcel(d));
      final loc = x['Theo địa điểm'];
      expect(cv(loc, 1, 3), 'Nhà A');
      expect(cv(loc, 3, 3), 500000);
      // Khoản thu muộn của HĐ tháng 3 tính vào địa điểm B.
      expect(cv(loc, 1, 4), 'Nhà B');
      expect(cv(loc, 3, 4), 3000000);
      expect(cv(loc, 5, 4), 200000);
      expect(cv(loc, 6, 4), 2800000);
      expect(cv(x['Tổng hợp'], 3, 3), 'Lê Văn Đức');
    });

    test('cả năm: đủ HĐ và chi phí 12 tháng', () async {
      await seed();
      final d = await ReportDataLoader.loadExportData(app, year: 2026);
      expect(d.periodLabel, 'Năm 2026');
      expect(d.invoices.length, 2);
      expect(d.expenses.length, 2);
      final x = Excel.decodeBytes(buildReportExcel(d));
      expect(cv(x['Chi phí'], 6, 5), 300000);
    });

    test('biểu đồ 6 tháng theo phạm vi địa điểm / tổng hợp', () async {
      await seed();
      final all = await ReportDataLoader.loadMonthlyFinance(app,
          month: 11, year: 2026);
      expect(all.last.collected, 3500000);
      expect(all.last.expense, 200000);
      final b = await ReportDataLoader.loadMonthlyFinance(app,
          month: 11, year: 2026, locationId: 2);
      expect(b.last.collected, 3000000);
      expect(b.last.expense, 200000);
      final a = await ReportDataLoader.loadMonthlyFinance(app,
          month: 11, year: 2026, locationId: 1);
      expect(a.last.collected, 500000);
      expect(a.last.expense, 0);
    });

    test('lấp đầy: chỉ tính phòng có khách hiện tại', () async {
      await seed();
      final o = await ReportDataLoader.loadOccupancy(app);
      expect(o.overall.total, 2);
      expect(o.overall.occupied, 1);
      expect(o.byLocation.length, 2);
      expect(o.byLocation.values.map((e) => e.occupied).toList()..sort(),
          [0, 1]);
    });
  });
}
