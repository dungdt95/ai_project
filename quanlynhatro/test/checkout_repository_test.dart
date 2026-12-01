import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/database/database_helper.dart';
import 'package:quanlynhatro/models/invoice.dart';
import 'package:quanlynhatro/models/payment.dart';
import 'package:quanlynhatro/models/room.dart';
import 'package:quanlynhatro/models/tenant.dart';
import 'package:quanlynhatro/providers/app_state.dart';
import 'package:quanlynhatro/repositories/checkout_repository.dart';
import 'package:quanlynhatro/utils/checkout_calc.dart';
import 'package:quanlynhatro/utils/report_calc.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/test_db.dart';

void main() {
  late Database db;
  late AppState app;
  late int roomId;
  late int tenantId;

  setUpAll(initFfi);

  Future<void> setUpTenant(int deposit) async {
    tenantId = await app.checkInTenant(Tenant(
        roomId: roomId,
        fullName: 'Nguyễn Văn A',
        deposit: deposit,
        contractStart: DateTime(2025, 1, 1)));
  }

  setUp(() async {
    db = await DatabaseHelper.openWithFactory(
        databaseFactory, inMemoryDatabasePath);
    DatabaseHelper.instance.setDatabaseForTest(db);
    await db.insert('locations', {'name': 'Loc 1'});
    app = AppState();
    await app.loadAll();
    roomId = await app.roomRepo
        .insert(Room(locationId: 1, roomNumber: '101', baseRent: 3000000));
  });

  tearDown(() async {
    DatabaseHelper.instance.setDatabaseForTest(null);
    await db.close();
  });

  /// HĐ tháng 11 còn nợ 500.000 (tiền phòng 1.000.000, đã thu 500.000).
  Future<int> novemberDebt() async {
    final id = await app.invoiceRepo.insert(Invoice(
        roomId: roomId,
        tenantId: tenantId,
        month: 11,
        year: 2026,
        rentFee: 1000000));
    await app.paymentRepo.add(Payment(
        invoiceId: id,
        amount: 500000,
        paidAt: DateTime(2026, 11, 20)));
    return id;
  }

  /// HĐ cuối: tiền phòng 10/31 ngày = 968.000, khấu trừ 200.000 -> 1.168.000.
  Invoice finalInvoice({Invoice? existing}) => buildFinalInvoice(
      FinalInvoiceInput(
        roomId: roomId,
        tenantId: tenantId,
        moveOut: DateTime(2026, 12, 10),
        rentFee: prorateByDays(3000000, 10, 31),
        elecOld: 0,
        elecNew: 0,
        elecUnitPrice: 3500,
        waterOld: 0,
        waterNew: 0,
        waterUnitPrice: 20000,
        deductions: const [DeductionItem('Vỡ cửa kính', 200000)],
        existing: existing,
      ));

  Future<List<Payment>> paymentsOf(int invoiceId) =>
      app.paymentRepo.listByInvoice(invoiceId);

  group('kịch bản mẫu: cọc 3.000.000, trả ngày 10, nợ 500.000, hư hỏng 200.000',
      () {
    test('hoàn lại 1.332.000; trừ cọc vào HĐ cũ trước rồi HĐ cuối', () async {
      await setUpTenant(3000000);
      final novId = await novemberDebt();

      final fin = finalInvoice();
      expect(fin.total, 1168000);
      final olds = oldDebtInvoices(await app.invoiceRepo.getByRoom(roomId),
          tenantId: tenantId, finalMonth: 12, finalYear: 2026);
      final st = calcSettlement(
          finalInvoice: fin, oldDebt: sumRemaining(olds), deposit: 3000000);
      expect(st.totalOwed, 1668000);
      expect(st.refund, 1332000);
      expect(st.extraToPay, 0);

      final out = await app.checkoutRepo.settle(
          tenantId: tenantId,
          moveOutDate: DateTime(2026, 12, 10),
          finalInvoice: fin);
      expect(out.depositUsed, 1668000);
      expect(out.refund, 1332000);
      expect(out.collectedNow, 0);

      // HĐ tháng 11: thêm 1 payment deposit 500.000 -> đã thu đủ.
      final nov = (await app.invoiceRepo.getById(novId))!;
      expect(nov.paymentStatus, PaymentStatus.paid);
      expect(nov.isPaid, isTrue);
      final novPays = await paymentsOf(novId);
      expect(novPays.last.method, Payment.methodDeposit);
      expect(novPays.last.amount, 500000);
      expect(novPays.last.methodLabel, 'Trừ tiền cọc');

      // HĐ tháng 12 mới tạo: deposit 1.168.000 -> đã thu đủ.
      final dec = (await app.invoiceRepo.getByRoomAndMonth(roomId, 12, 2026))!;
      expect(dec.id, out.finalInvoiceId);
      expect(dec.rentFee, 968000);
      expect(dec.extraFee, 200000);
      expect(dec.extraFeeNote, contains('Vỡ cửa kính'));
      expect(dec.notes, 'Quyết toán trả phòng 10/12/2026');
      expect(dec.paymentStatus, PaymentStatus.paid);
      final decPays = await paymentsOf(dec.id!);
      expect(decPays.single.method, Payment.methodDeposit);
      expect(decPays.single.amount, 1168000);

      // Khách vào lịch sử, phòng Trống.
      final t = (await app.tenantRepo.getById(tenantId))!;
      expect(t.isCurrent, isFalse);
      expect(t.moveOutDate, DateTime(2026, 12, 10));
      expect((await app.roomRepo.getById(roomId))!.status, 'vacant');
      expect(await app.tenantRepo.getCurrentByRoom(roomId), isNull);
    });

    test('báo cáo tháng 12: doanh thu = HĐ cuối; thực thu gồm tiền trừ cọc',
        () async {
      await setUpTenant(3000000);
      await novemberDebt();
      await app.checkoutRepo.settle(
          tenantId: tenantId,
          moveOutDate: DateTime(2026, 12, 10),
          finalInvoice: finalInvoice());
      final invoices = await app.invoiceRepo.getByMonth(12, 2026);
      final pays = await app.paymentRepo.listPaidInMonth(12, 2026);
      final r = calcMonthReport(
          month: 12, year: 2026, invoices: invoices, payments: pays);
      expect(r.revenue, 1168000);
      expect(r.collected, 1668000); // 500.000 (nợ T11) + 1.168.000, đều là deposit
      expect(r.outstanding, 0);
    });
  });

  group('cọc không đủ', () {
    test('trừ hết cọc, khách đóng thêm tiền mặt ngay -> mọi HĐ đã thu', () async {
      await setUpTenant(1000000);
      final novId = await novemberDebt();
      final out = await app.checkoutRepo.settle(
          tenantId: tenantId,
          moveOutDate: DateTime(2026, 12, 10),
          finalInvoice: finalInvoice(),
          collectMethod: Payment.methodCash);
      expect(out.depositUsed, 1000000);
      expect(out.refund, 0);
      expect(out.collectedNow, 668000);

      final nov = (await app.invoiceRepo.getById(novId))!;
      final dec = (await app.invoiceRepo.getByRoomAndMonth(roomId, 12, 2026))!;
      expect(nov.paymentStatus, PaymentStatus.paid);
      expect(dec.paymentStatus, PaymentStatus.paid);
      // Cọc 1.000.000: 500.000 vào T11 (cũ nhất trước), 500.000 vào T12.
      expect((await paymentsOf(novId)).where((p) => p.method == 'deposit').single.amount,
          500000);
      final decPays = await paymentsOf(dec.id!);
      expect(decPays.firstWhere((p) => p.method == 'deposit').amount, 500000);
      expect(decPays.firstWhere((p) => p.method == 'cash').amount, 668000);
    });

    test('chưa thu phần đóng thêm -> HĐ cuối còn nợ, hiển thị Thu 1 phần',
        () async {
      await setUpTenant(1000000);
      await novemberDebt();
      await app.checkoutRepo.settle(
          tenantId: tenantId,
          moveOutDate: DateTime(2026, 12, 10),
          finalInvoice: finalInvoice());
      final dec = (await app.invoiceRepo.getByRoomAndMonth(roomId, 12, 2026))!;
      expect(dec.paymentStatus, PaymentStatus.partial);
      expect(dec.remaining, 668000);
    });

    test('không có cọc, không nợ: chỉ còn HĐ cuối chưa thu', () async {
      await setUpTenant(0);
      final out = await app.checkoutRepo.settle(
          tenantId: tenantId,
          moveOutDate: DateTime(2026, 12, 10),
          finalInvoice: finalInvoice());
      expect(out.depositUsed, 0);
      final dec = (await app.invoiceRepo.getByRoomAndMonth(roomId, 12, 2026))!;
      expect(dec.paymentStatus, PaymentStatus.unpaid);
      expect(await paymentsOf(dec.id!), isEmpty);
    });
  });

  group('đã có HĐ tháng trả phòng', () {
    test('cập nhật HĐ đó (không tạo trùng), giữ payments đã thu', () async {
      await setUpTenant(3000000);
      final exId = await app.invoiceRepo.insert(Invoice(
          roomId: roomId,
          tenantId: tenantId,
          month: 12,
          year: 2026,
          rentFee: 3000000));
      await app.paymentRepo.add(Payment(invoiceId: exId, amount: 400000));
      final existing = (await app.invoiceRepo.getById(exId))!;

      final fin = finalInvoice(existing: existing);
      final st = calcSettlement(finalInvoice: fin, oldDebt: 0, deposit: 3000000);
      // 1.168.000 - 400.000 đã thu = 768.000 còn phải trả.
      expect(st.finalDue, 768000);
      expect(st.refund, 3000000 - 768000);

      final out = await app.checkoutRepo.settle(
          tenantId: tenantId,
          moveOutDate: DateTime(2026, 12, 10),
          finalInvoice: fin);
      expect(out.finalInvoiceId, exId);
      final all = await app.invoiceRepo.getByRoom(roomId);
      expect(all.length, 1);
      expect(all.single.rentFee, 968000);
      expect(all.single.paymentStatus, PaymentStatus.paid);
      final pays = await paymentsOf(exId);
      expect(pays.length, 2);
      expect(pays.last.amount, 768000);
      expect(pays.last.method, Payment.methodDeposit);
    });

    test('HĐ cuối tạo mới mà tháng đó đã có HĐ -> từ chối, không ghi gì',
        () async {
      await setUpTenant(3000000);
      await app.invoiceRepo.insert(Invoice(
          roomId: roomId, tenantId: tenantId, month: 12, year: 2026, rentFee: 1));
      expect(
          () => app.checkoutRepo.settle(
              tenantId: tenantId,
              moveOutDate: DateTime(2026, 12, 10),
              finalInvoice: finalInvoice()),
          throwsA(isA<CheckoutException>()));
      await Future<void>.delayed(Duration.zero);
      expect((await app.tenantRepo.getById(tenantId))!.isCurrent, isTrue);
      expect((await app.roomRepo.getById(roomId))!.status, 'occupied');
    });
  });

  group('chỉ quyết toán khách hiện tại', () {
    test('khách đã trả phòng -> CheckoutException, rollback sạch', () async {
      await setUpTenant(3000000);
      await app.markTenantLeft((await app.tenantRepo.getById(tenantId))!);
      await expectLater(
          app.checkoutRepo.settle(
              tenantId: tenantId,
              moveOutDate: DateTime(2026, 12, 10),
              finalInvoice: finalInvoice()),
          throwsA(isA<CheckoutException>()));
      expect(await app.invoiceRepo.getByRoom(roomId), isEmpty);
    });

    test('quyết toán 2 lần: lần 2 bị từ chối, không tạo thêm HĐ/payment',
        () async {
      await setUpTenant(3000000);
      await app.checkoutRepo.settle(
          tenantId: tenantId,
          moveOutDate: DateTime(2026, 12, 10),
          finalInvoice: finalInvoice());
      await expectLater(
          app.checkoutRepo.settle(
              tenantId: tenantId,
              moveOutDate: DateTime(2026, 12, 10),
              finalInvoice: finalInvoice()),
          throwsA(isA<CheckoutException>()));
      expect((await app.invoiceRepo.getByRoom(roomId)).length, 1);
    });

    test('HĐ không thuộc phòng của khách -> từ chối', () async {
      await setUpTenant(3000000);
      final other = await app.roomRepo
          .insert(Room(locationId: 1, roomNumber: '102', baseRent: 1000000));
      final bad = finalInvoice().copyWith(roomId: other);
      await expectLater(
          app.checkoutRepo.settle(
              tenantId: tenantId,
              moveOutDate: DateTime(2026, 12, 10),
              finalInvoice: bad),
          throwsA(isA<CheckoutException>()));
    });

    test('nút "Đánh dấu đã trả phòng" cũ vẫn chạy như trước', () async {
      await setUpTenant(3000000);
      await app.markTenantLeft((await app.tenantRepo.getById(tenantId))!);
      final t = (await app.tenantRepo.getById(tenantId))!;
      expect(t.isCurrent, isFalse);
      expect(t.moveOutDate, isNotNull);
      expect((await app.roomRepo.getById(roomId))!.status, 'vacant');
    });
  });
}
