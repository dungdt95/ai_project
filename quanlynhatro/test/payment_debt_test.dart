import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/database/database_helper.dart';
import 'package:quanlynhatro/models/invoice.dart';
import 'package:quanlynhatro/models/payment.dart';
import 'package:quanlynhatro/models/room.dart';
import 'package:quanlynhatro/models/tenant.dart';
import 'package:quanlynhatro/providers/app_state.dart';
import 'package:quanlynhatro/utils/report_calc.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/test_db.dart';

void main() {
  late Database db;
  late AppState app;
  late int roomId;

  setUpAll(initFfi);

  setUp(() async {
    db = await DatabaseHelper.openWithFactory(
        databaseFactory, inMemoryDatabasePath);
    DatabaseHelper.instance.setDatabaseForTest(db);
    await db.insert('locations', {'name': 'Loc 1'});
    app = AppState();
    await app.loadAll();
    roomId = await app.roomRepo
        .insert(Room(locationId: 1, roomNumber: '101', baseRent: 1000000));
  });

  tearDown(() async {
    DatabaseHelper.instance.setDatabaseForTest(null);
    await db.close();
  });

  Invoice inv(int month, {int rent = 1000000, int year = 2026}) =>
      Invoice(roomId: roomId, month: month, year: year, rentFee: rent);

  Future<Invoice> reload(int id) async => (await app.invoiceRepo.getById(id))!;

  group('thu nhiều lần', () {
    test('paidAmount không phải cột, toMap không ghi paidAmount', () {
      final i = inv(1).copyWith(paidAmount: 500);
      expect(i.toMap().containsKey('paid_amount'), isFalse);
    });

    test('thu 1 phần -> partial; thu nốt -> paid; is_paid đồng bộ', () async {
      final id = await app.invoiceRepo.insert(inv(11));
      expect((await reload(id)).paymentStatus, PaymentStatus.unpaid);

      await app.paymentRepo.add(Payment(invoiceId: id, amount: 500000));
      var i = await reload(id);
      expect(i.paidAmount, 500000);
      expect(i.remaining, 500000);
      expect(i.paymentStatus, PaymentStatus.partial);
      expect(i.isPaid, isFalse);

      await app.paymentRepo.add(Payment(
          invoiceId: id, amount: 500000, method: Payment.methodCash));
      i = await reload(id);
      expect(i.paymentStatus, PaymentStatus.paid);
      expect(i.isPaid, isTrue);
      expect(i.paidDate, isNotNull);

      // xóa 1 lần -> quay lại partial, is_paid=0, paid_date=null
      final list = await app.paymentRepo.listByInvoice(id);
      await app.paymentRepo.deleteById(list.last.id!);
      i = await reload(id);
      expect(i.paymentStatus, PaymentStatus.partial);
      expect(i.isPaid, isFalse);
      expect(i.paidDate, isNull);
    });

    test('tick nhanh = payment bằng remaining; bỏ tick xóa hết; hoàn tác khôi phục',
        () async {
      final id = await app.invoiceRepo.insert(inv(11));
      await app.paymentRepo.add(Payment(invoiceId: id, amount: 300000));
      final before = await app.paymentRepo.listByInvoice(id);

      await app.paymentRepo.markPaidQuick(id);
      var list = await app.paymentRepo.listByInvoice(id);
      expect(list.length, 2);
      expect(list.last.amount, 700000);
      expect((await reload(id)).isPaid, isTrue);

      // markPaidQuick lần nữa không làm gì (hết nợ)
      await app.paymentRepo.markPaidQuick(id);
      expect((await app.paymentRepo.listByInvoice(id)).length, 2);

      await app.paymentRepo.deleteByInvoice(id);
      expect(await app.paymentRepo.listByInvoice(id), isEmpty);
      expect((await reload(id)).isPaid, isFalse);

      // Hoàn tác: khôi phục đúng danh sách ban đầu (1 lần thu 300.000)
      await app.paymentRepo.replaceAll(id, before);
      list = await app.paymentRepo.listByInvoice(id);
      expect(list.length, 1);
      expect(list.single.amount, 300000);
      expect((await reload(id)).paymentStatus, PaymentStatus.partial);
    });

    test('sửa HĐ làm đổi tổng -> is_paid đồng bộ lại theo payments', () async {
      final id = await app.invoiceRepo.insert(inv(11));
      await app.paymentRepo.markPaidQuick(id);
      expect((await reload(id)).isPaid, isTrue);
      // tăng tiền phòng -> chưa đủ nữa
      await app.invoiceRepo.update((await reload(id)).copyWith(rentFee: 1200000));
      final i = await reload(id);
      expect(i.isPaid, isFalse);
      expect(i.paymentStatus, PaymentStatus.partial);
      expect(i.remaining, 200000);
    });

    test('sumByInvoice / sumByInvoices', () async {
      final a = await app.invoiceRepo.insert(inv(10));
      final b = await app.invoiceRepo.insert(inv(11));
      await app.paymentRepo.add(Payment(invoiceId: a, amount: 100));
      await app.paymentRepo.add(Payment(invoiceId: a, amount: 200));
      await app.paymentRepo.add(Payment(invoiceId: b, amount: 50));
      expect(await app.paymentRepo.sumByInvoice(a), 300);
      expect(await app.paymentRepo.sumByInvoices([a, b]), {a: 300, b: 50});
    });
  });

  group('kết chuyển nợ', () {
    test('tháng N thiếu 500.000 -> N+1 cộng nợ cũ, Còn nợ không nhân đôi',
        () async {
      final n = await app.invoiceRepo.insert(inv(10));
      await app.paymentRepo.add(Payment(invoiceId: n, amount: 500000));
      expect((await reload(n)).paymentStatus, PaymentStatus.partial);

      // gợi ý nợ cũ
      final cand = await app.invoiceRepo.getCarryCandidate(roomId, 11, 2026);
      expect(cand, isNotNull);
      expect(cand!.remaining, 500000);

      final n1 = await app.invoiceRepo.insertWithCarry(inv(11), cand.id);
      final oldInv = await reload(n);
      final newInv = await reload(n1);
      expect(oldInv.debtCarriedTo, n1);
      expect(oldInv.paymentStatus, PaymentStatus.carried);
      expect(newInv.prevDebt, 500000);
      expect(newInv.amountDue, 1500000);
      expect(newInv.remaining, 1500000);
      // Không còn gợi ý lần nữa cho HĐ cũ đã kết chuyển
      expect(await app.invoiceRepo.getCarryCandidate(roomId, 11, 2026), isNull);

      // Báo cáo tháng 10: nợ 0 (đã kết chuyển); tháng 11: nợ 1.500.000.
      // Cộng 2 tháng: 1.500.000 - gồm 500.000 nợ cũ đúng 1 lần.
      final s10 = calcMonthReport(
          month: 10,
          year: 2026,
          invoices: await app.invoiceRepo.getByMonth(10, 2026),
          payments: await app.paymentRepo.listPaidInMonth(10, 2026));
      final s11 = calcMonthReport(
          month: 11,
          year: 2026,
          invoices: await app.invoiceRepo.getByMonth(11, 2026),
          payments: await app.paymentRepo.listPaidInMonth(11, 2026));
      expect(s10.outstanding, 0);
      expect(s11.outstanding, 1500000);
      expect(s10.outstanding + s11.outstanding, 1500000); // = 1.000.000 + 500.000
      // Doanh thu không gồm nợ cũ
      expect(s11.revenue, 1000000);
    });

    test('getCarryCandidate: HĐ trước đã thu đủ thì không gợi ý', () async {
      final n = await app.invoiceRepo.insert(inv(10));
      await app.paymentRepo.markPaidQuick(n);
      expect(await app.invoiceRepo.getCarryCandidate(roomId, 11, 2026), isNull);
    });

    test('thu nợ ở HĐ mới: đủ phải trả (gồm nợ cũ) mới là đã thu', () async {
      final n = await app.invoiceRepo.insert(inv(10));
      await app.paymentRepo.add(Payment(invoiceId: n, amount: 500000));
      final n1 = await app.invoiceRepo.insertWithCarry(inv(11), n);
      await app.paymentRepo.markPaidQuick(n1); // = remaining = 1.500.000
      final i = await reload(n1);
      expect(i.paidAmount, 1500000);
      expect(i.isPaid, isTrue);
      expect(i.paymentStatus, PaymentStatus.paid);
      final s = calcMonthReport(
          month: 11,
          year: 2026,
          invoices: [i],
          payments: await app.paymentRepo.listPaidInMonth(11, 2026));
      expect(s.outstanding, 0);
    });

    test('xóa HĐ mới -> gỡ debt_carried_to của HĐ cũ (nợ mở lại)', () async {
      final n = await app.invoiceRepo.insert(inv(10));
      await app.paymentRepo.add(Payment(invoiceId: n, amount: 500000));
      final n1 = await app.invoiceRepo.insertWithCarry(inv(11), n);
      await app.paymentRepo.add(Payment(invoiceId: n1, amount: 100000));
      expect((await reload(n)).debtCarriedTo, n1);

      await app.invoiceRepo.delete(n1);
      expect(await app.invoiceRepo.getById(n1), isNull);
      final old = await reload(n);
      expect(old.debtCarriedTo, isNull);
      expect(old.paymentStatus, PaymentStatus.partial);
      expect(old.remaining, 500000);
      // payments của HĐ mới bị xóa; payments của HĐ cũ còn nguyên
      expect(await db.query('payments', where: 'invoice_id = ?', whereArgs: [n1]),
          isEmpty);
      expect(await app.paymentRepo.sumByInvoice(n), 500000);
    });

    test('insertWithCarry bỏ qua nếu HĐ cũ hết nợ hoặc đã kết chuyển',
        () async {
      final n = await app.invoiceRepo.insert(inv(10));
      await app.paymentRepo.add(Payment(invoiceId: n, amount: 400000));
      final a = await app.invoiceRepo.insertWithCarry(inv(11), n);
      // lần 2 dùng lại cùng HĐ cũ: đã carried -> không cộng nữa
      final b = await app.invoiceRepo.insertWithCarry(inv(12), n);
      expect((await reload(a)).prevDebt, 600000);
      expect((await reload(b)).prevDebt, 0);
      expect((await reload(n)).debtCarriedTo, a);
    });
  });

  group('cascade', () {
    test('RoomRepository.delete xóa payments + room_members + khách + HĐ',
        () async {
      final otherRoom = await app.roomRepo
          .insert(Room(locationId: 1, roomNumber: '102', baseRent: 1));
      final tid =
          await app.tenantRepo.insert(Tenant(roomId: roomId, fullName: 'A'));
      await db.insert('room_members',
          {'tenant_id': tid, 'full_name': 'Người ở cùng'});
      final i1 = await app.invoiceRepo.insert(inv(10));
      await app.paymentRepo.add(Payment(invoiceId: i1, amount: 1000));
      // dữ liệu phòng khác phải còn nguyên
      final oi = await app.invoiceRepo.insert(
          Invoice(roomId: otherRoom, month: 10, year: 2026, rentFee: 5));
      await app.paymentRepo.add(Payment(invoiceId: oi, amount: 5));
      final otid = await app.tenantRepo
          .insert(Tenant(roomId: otherRoom, fullName: 'B'));
      await db.insert(
          'room_members', {'tenant_id': otid, 'full_name': 'Khác'});

      await app.roomRepo.delete(roomId);

      expect(await db.query('payments'), hasLength(1));
      expect((await db.query('payments')).single['invoice_id'], oi);
      expect(await db.query('room_members'), hasLength(1));
      expect(await db.query('tenants'), hasLength(1));
      expect(await db.query('invoices'), hasLength(1));
      expect(await app.roomRepo.getById(roomId), isNull);
    });

    test('InvoiceRepository.delete xóa payments của HĐ', () async {
      final i1 = await app.invoiceRepo.insert(inv(10));
      await app.paymentRepo.add(Payment(invoiceId: i1, amount: 1000));
      await app.invoiceRepo.delete(i1);
      expect(await db.query('payments'), isEmpty);
    });

    test('TenantRepository.delete xóa room_members; Location.delete xóa expenses',
        () async {
      final tid =
          await app.tenantRepo.insert(Tenant(roomId: roomId, fullName: 'A'));
      await db.insert('room_members', {'tenant_id': tid, 'full_name': 'X'});
      await app.tenantRepo.delete(tid);
      expect(await db.query('room_members'), isEmpty);

      final locId = await app.locationRepo.insert(
          (await app.locationRepo.getById(1))!.copyWith(name: 'Loc 2'));
      await db.insert('expenses', {
        'location_id': locId,
        'month': 1,
        'year': 2026,
        'category': 'other',
        'title': 'x',
        'amount': 1
      });
      await app.locationRepo.delete(locId);
      expect(await db.query('expenses'), isEmpty);
    });
  });

  group('lịch sử khách', () {
    test('markTenantLeft ghi move_out_date = hôm nay', () async {
      final tid =
          await app.tenantRepo.insert(Tenant(roomId: roomId, fullName: 'A'));
      await app.markTenantLeft((await app.tenantRepo.getById(tid))!);
      final t = (await app.tenantRepo.getById(tid))!;
      expect(t.isCurrent, isFalse);
      final now = DateTime.now();
      expect(t.moveOutDate, isNotNull);
      expect(DateTime(t.moveOutDate!.year, t.moveOutDate!.month,
              t.moveOutDate!.day),
          DateTime(now.year, now.month, now.day));
    });
  });
}
