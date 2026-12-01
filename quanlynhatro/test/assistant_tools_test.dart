import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/database/database_helper.dart';
import 'package:quanlynhatro/models/expense.dart';
import 'package:quanlynhatro/models/invoice.dart';
import 'package:quanlynhatro/models/payment.dart';
import 'package:quanlynhatro/models/room.dart';
import 'package:quanlynhatro/models/tenant.dart';
import 'package:quanlynhatro/providers/app_state.dart';
import 'package:quanlynhatro/services/ai/assistant_tools.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/test_db.dart';

void main() {
  late Database db;
  late AppState app;
  late AssistantTools tools;
  // "Hôm nay" cố định: 15/12/2026
  final now = DateTime(2026, 12, 15, 10);
  late int r201, r202, r301;

  setUpAll(initFfi);

  Future<int> addInvoice(int roomId, int tenantId, int month, int year,
      {int rent = 3000000,
      int elecUsed = 100,
      int waterUsed = 5,
      int paid = 0,
      int prevDebt = 0}) async {
    final id = await app.invoiceRepo.insert(Invoice(
      roomId: roomId,
      tenantId: tenantId,
      month: month,
      year: year,
      rentFee: rent,
      elecOld: 1000,
      elecNew: 1000 + elecUsed,
      elecUnitPrice: 3500,
      waterOld: 100,
      waterNew: 100 + waterUsed,
      waterUnitPrice: 30000,
      prevDebt: prevDebt,
    ));
    if (paid > 0) {
      await app.paymentRepo.add(Payment(
          invoiceId: id,
          amount: paid,
          paidAt: DateTime(year, month, 20),
          method: 'cash'));
    }
    return id;
  }

  setUp(() async {
    db = await DatabaseHelper.openWithFactory(
        databaseFactory, inMemoryDatabasePath);
    DatabaseHelper.instance.setDatabaseForTest(db);
    await db.insert('locations', {'name': 'Nhà A'});
    await db.insert('locations', {'name': 'Nhà B'});
    app = AppState();
    await app.loadAll(); // chọn địa điểm đầu = Nhà A
    r201 = await app.roomRepo
        .insert(Room(locationId: 1, roomNumber: '201', baseRent: 3000000));
    r202 = await app.roomRepo
        .insert(Room(locationId: 1, roomNumber: '202', baseRent: 3200000));
    r301 = await app.roomRepo
        .insert(Room(locationId: 2, roomNumber: '301', baseRent: 2500000));
    final t1 = await app.tenantRepo.insert(Tenant(
        roomId: r201,
        fullName: 'Nguyễn An',
        phone: '0900000001',
        idCard: '001099000001',
        contractEnd: DateTime(2026, 12, 30)));
    final t2 = await app.tenantRepo.insert(Tenant(
        roomId: r202,
        fullName: 'Trần Bình',
        phone: '0900000002',
        contractEnd: DateTime(2026, 12, 1))); // đã quá hạn 14 ngày
    final t3 = await app.tenantRepo.insert(Tenant(
        roomId: r301,
        fullName: 'Lê Cường',
        contractEnd: DateTime(2027, 12, 31)));
    await app.reloadRooms();

    // Tháng 12/2026
    await addInvoice(r201, t1, 12, 2026); // chưa thu
    await addInvoice(r202, t2, 12, 2026, rent: 3200000, paid: 1000000); // thu một phần
    await addInvoice(r301, t3, 12, 2026); // địa điểm B, chưa thu
    // Tháng 9-11 để so sánh bất thường (201: ~100 kWh/tháng)
    for (final m in [9, 10, 11]) {
      await addInvoice(r201, t1, m, 2026, paid: 3000000 + 100 * 3500 + 5 * 30000);
      await addInvoice(r202, t2, m, 2026,
          rent: 3200000,
          elecUsed: 100, waterUsed: 5, paid: 3200000 + 100 * 3500 + 5 * 30000);
    }
    tools = AssistantTools(app, now: () => now);
  });

  tearDown(() async {
    DatabaseHelper.instance.setDatabaseForTest(null);
    await db.close();
  });

  test('getUnpaidInvoices: đúng phòng/số tiền, mặc định địa điểm hiện tại', () async {
    final r = await tools.getUnpaidInvoices(month: 12, year: 2026);
    expect(r['scope'], 'Nhà A');
    expect(r['unpaidCount'], 2); // 201 + 202 (không có 301 của Nhà B)
    final list = (r['invoices'] as List).cast<Map<String, dynamic>>();
    expect(list.map((e) => e['room']), ['201', '202']);
    const total201 = 3000000 + 100 * 3500 + 5 * 30000;
    expect(list[0]['remainingVnd'], total201);
    expect(list[0]['status'], 'chưa thu');
    expect(list[0]['tenant'], 'Nguyễn An');
    expect(list[1]['paidVnd'], 1000000);
    expect(list[1]['remainingVnd'], 3200000 + 100 * 3500 + 5 * 30000 - 1000000);
    expect(list[1]['status'], 'thu một phần');
    expect(r['totalRemainingVnd'],
        (list[0]['remainingVnd'] as int) + (list[1]['remainingVnd'] as int));
  });

  test('getUnpaidInvoices: location=all gồm cả Nhà B; bỏ trống tháng = tháng hiện tại',
      () async {
    final r = await tools.getUnpaidInvoices(location: 'all');
    expect(r['month'], 12);
    expect(r['year'], 2026);
    expect(r['unpaidCount'], 3);
    final byName = await tools.getUnpaidInvoices(location: 'nhà b');
    expect(byName['unpaidCount'], 1);
    expect(byName['scope'], 'Nhà B');
  });

  test('getUnpaidInvoices: tháng đã thu đủ -> rỗng; tháng sai -> error', () async {
    final r = await tools.getUnpaidInvoices(month: 11, year: 2026);
    expect(r['unpaidCount'], 0);
    expect(r['invoices'], isEmpty);
    expect((await tools.getUnpaidInvoices(month: 13, year: 2026))['error'],
        isNotNull);
  });

  test('getRoomHistory: số tháng, thứ tự mới -> cũ, khách hiện tại', () async {
    final r = await tools.getRoomHistory(room: '201', months: 3);
    expect(r['currentTenant'], 'Nguyễn An');
    expect(r['contractEnd'], '30/12/2026');
    final list = (r['invoices'] as List).cast<Map<String, dynamic>>();
    expect(list.length, 3);
    expect(list.map((e) => e['month']), [12, 11, 10]);
    expect(list[0]['electricityKwh'], 100);
    expect(list[0]['waterM3'], 5);
    expect(list[1]['status'], 'đã thu đủ');
    expect((await tools.getRoomHistory(room: '999'))['error'], isNotNull);
    // phòng của Nhà B không thấy ở phạm vi Nhà A
    expect((await tools.getRoomHistory(room: '301'))['error'], isNotNull);
    expect((await tools.getRoomHistory(room: '301', location: 'all'))['room'],
        '301');
  });

  test('getMonthlyFinanceSummary: doanh thu/thực thu/nợ/chi/lợi nhuận', () async {
    await app.expenseRepo.insert(Expense(
        locationId: 1,
        category: ExpenseCategory.repair,
        title: 'Sửa vòi',
        amount: 400000,
        expenseDate: DateTime(2026, 12, 5),
        month: 12,
        year: 2026));
    await app.expenseRepo.insert(Expense(
        locationId: 2,
        category: ExpenseCategory.internet,
        title: 'Mạng',
        amount: 999000,
        expenseDate: DateTime(2026, 12, 6),
        month: 12,
        year: 2026));
    final r = await tools.getMonthlyFinanceSummary(month: 12, year: 2026);
    const t201 = 3000000 + 100 * 3500 + 5 * 30000;
    const t202 = 3200000 + 100 * 3500 + 5 * 30000;
    expect(r['scope'], 'Nhà A');
    expect(r['revenueVnd'], t201 + t202);
    expect(r['collectedVnd'], 1000000);
    expect(r['outstandingVnd'], t201 + t202 - 1000000);
    expect(r['expenseVnd'], 400000);
    expect(r['netProfitVnd'], 1000000 - 400000);
    expect(r['expenseByCategoryVnd'], {'Sửa chữa': 400000});

    final all = await tools.getMonthlyFinanceSummary(
        month: 12, year: 2026, location: 'all');
    expect(all['expenseVnd'], 400000 + 999000);
    expect(all['invoiceCount'], 3);
  });

  test('getExpiringContracts: sắp hết hạn + đã quá hạn, sắp theo ngày', () async {
    final r = await tools.getExpiringContracts(days: 30);
    final list = (r['contracts'] as List).cast<Map<String, dynamic>>();
    expect(list.map((e) => e['room']), ['202', '201']);
    expect(list[0]['daysLeft'], -14);
    expect(list[0]['status'], 'đã quá hạn');
    expect(list[1]['daysLeft'], 15);
    expect(list[1]['status'], 'sắp hết hạn');
    expect((await tools.getExpiringContracts(days: 10))['count'], 1);
    expect((await tools.getExpiringContracts(days: 400, location: 'all'))['count'],
        3);
  });

  test('detectUsageAnomalies: > 2.5x TB 3 tháng trước', () async {
    // Thêm HĐ tháng 12 cho 201 dùng 400 kWh (TB 100) - đã có HĐ 12 nên sửa.
    final inv = (await app.invoiceRepo.getByRoomAndMonth(r201, 12, 2026))!;
    await app.invoiceRepo.update(inv.copyWith(elecNew: inv.elecOld + 400));
    final r = await tools.detectUsageAnomalies(month: 12, year: 2026);
    final list = (r['anomalies'] as List).cast<Map<String, dynamic>>();
    expect(list.length, 1);
    expect(list.single['room'], '201');
    expect(list.single['type'], 'điện');
    expect(list.single['usedThisMonth'], 400);
    expect(list.single['averagePrevMonths'], 100.0);
    expect(list.single['previousMonthsCount'], 3);
    expect(r['roomsCompared'], 2); // 201, 202 (301 không có lịch sử)
  });

  test('detectUsageAnomalies: giảm bất thường; bình thường không báo', () async {
    var r = await tools.detectUsageAnomalies(month: 12, year: 2026);
    expect(r['anomalyCount'], 0);
    final inv = (await app.invoiceRepo.getByRoomAndMonth(r202, 12, 2026))!;
    await app.invoiceRepo.update(inv.copyWith(elecNew: inv.elecOld + 10));
    r = await tools.detectUsageAnomalies(month: 12, year: 2026);
    final list = (r['anomalies'] as List).cast<Map<String, dynamic>>();
    expect(list.single['room'], '202');
    expect(list.single['anomaly'], contains('thấp'));
  });

  test('classifyUsage: ngưỡng 2.5x và mức chênh tối thiểu', () {
    expect(classifyUsage(251, 100, minDelta: 20), UsageFlag.spike);
    expect(classifyUsage(250, 100, minDelta: 20), UsageFlag.normal);
    expect(classifyUsage(3, 1, minDelta: 3), UsageFlag.normal); // 3x nhưng chênh 2
    expect(classifyUsage(4, 1, minDelta: 3), UsageFlag.spike);
    expect(classifyUsage(10, 100, minDelta: 20), UsageFlag.drop);
    expect(classifyUsage(50, 0, minDelta: 20), UsageFlag.normal);
  });

  test('execute: định tuyến theo tên, tham số chuỗi, hàm không tồn tại', () async {
    final ok = await tools.execute(
        'getUnpaidInvoices', {'month': '12', 'year': 2026.0});
    expect(ok['unpaidCount'], 2);
    final bad = await tools.execute('dropAllTables', {});
    expect(bad['error'], contains('dropAllTables'));
    expect(AssistantTools.toolNames.length, 5);
    // khai báo khớp danh sách hàm thực thi
    expect(assistantFunctionDeclarations.map((d) => d['name']).toSet(),
        AssistantTools.toolNames);
  });

  test('kết quả không chứa SĐT/CCCD', () async {
    final all = <Map<String, dynamic>>[
      await tools.getUnpaidInvoices(location: 'all'),
      await tools.getRoomHistory(room: '201'),
      await tools.getExpiringContracts(days: 1000, location: 'all'),
      await tools.detectUsageAnomalies(month: 12, year: 2026, location: 'all'),
      await tools.getMonthlyFinanceSummary(month: 12, year: 2026),
    ];
    final json = jsonEncode(all);
    expect(json.contains('0900000001'), isFalse);
    expect(json.contains('0900000002'), isFalse);
    expect(json.contains('001099000001'), isFalse);
    expect(json.contains('Nguyễn An'), isTrue); // tên khách thì có
  });

  test('chỉ đọc: gọi mọi hàm không làm đổi dữ liệu', () async {
    Future<int> count(String t) async =>
        (await db.rawQuery('SELECT COUNT(*) c FROM $t')).first['c'] as int;
    final before = [
      await count('invoices'),
      await count('payments'),
      await count('tenants'),
      await count('rooms'),
      await count('expenses'),
    ];
    for (final n in AssistantTools.toolNames) {
      await tools.execute(n, {'room': '201', 'month': 12, 'year': 2026});
    }
    final after = [
      await count('invoices'),
      await count('payments'),
      await count('tenants'),
      await count('rooms'),
      await count('expenses'),
    ];
    expect(after, before);
  });
}
