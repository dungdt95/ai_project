import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/database/database_helper.dart';
import 'package:quanlynhatro/models/invoice.dart';
import 'package:quanlynhatro/models/payment.dart';
import 'package:quanlynhatro/models/room.dart';
import 'package:quanlynhatro/models/tenant.dart';
import 'package:quanlynhatro/providers/app_state.dart';
import 'package:quanlynhatro/services/ai/bank_reconcile_service.dart';
import 'package:quanlynhatro/services/ai/reconcile_writer.dart';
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
        .insert(Room(locationId: 1, roomNumber: '101', baseRent: 2000000));
  });

  tearDown(() async {
    DatabaseHelper.instance.setDatabaseForTest(null);
    await db.close();
  });

  Future<int> newInvoice(int month) => app.invoiceRepo
      .insert(Invoice(roomId: roomId, month: month, year: 2026, rentFee: 2000000));

  MatchSuggestion sug(int invoiceId, int remaining, int amount, String content) =>
      MatchSuggestion(
        txn: BankTxn(amount: amount, content: content),
        candidate: ReconcileCandidate(
            invoiceId: invoiceId, roomNumber: '101', remaining: remaining),
        level: MatchLevel.strong,
        reason: '',
      );

  test('chưa gọi applyReconcileSuggestions (chưa xác nhận) -> không có payment',
      () async {
    final id = await newInvoice(11);
    final candidates = [
      ReconcileCandidate(invoiceId: id, roomNumber: '101', remaining: 2000000)
    ];
    // Khớp xong vẫn KHÔNG ghi gì: ghi chỉ xảy ra khi UI gọi writer sau xác nhận.
    matchTransactions([const BankTxn(amount: 2000000, content: 'phong 101')],
        candidates);
    expect(await app.paymentRepo.listByInvoice(id), isEmpty);
    expect((await app.invoiceRepo.getById(id))!.isPaid, isFalse);
  });

  test('xác nhận strong: ghi payment transfer + note, HĐ thành đã thu', () async {
    final id = await newInvoice(11);
    final n = await applyReconcileSuggestions(
      invoiceRepo: app.invoiceRepo,
      paymentRepo: app.paymentRepo,
      selected: [sug(id, 2000000, 2000000, 'PHONG 101')],
      now: DateTime(2026, 12, 5, 9),
    );
    expect(n, 1);
    final pays = await app.paymentRepo.listByInvoice(id);
    expect(pays.single.amount, 2000000);
    expect(pays.single.method, Payment.methodTransfer);
    expect(pays.single.note, 'Đối khớp CK: PHONG 101 | 2000000đ');
    expect(pays.single.paidAt, DateTime(2026, 12, 5, 9));
    final inv = (await app.invoiceRepo.getById(id))!;
    expect(inv.paymentStatus, PaymentStatus.paid);
    expect(inv.isPaid, isTrue);
  });

  test('partial: ghi đúng số CK, HĐ thành Thu 1 phần', () async {
    final id = await newInvoice(11);
    await applyReconcileSuggestions(
      invoiceRepo: app.invoiceRepo,
      paymentRepo: app.paymentRepo,
      selected: [sug(id, 2000000, 500000, 'p101')],
    );
    final inv = (await app.invoiceRepo.getById(id))!;
    expect(inv.paidAmount, 500000);
    expect(inv.paymentStatus, PaymentStatus.partial);
  });

  test('số CK dư (review) được cắt về phần còn thiếu, không thu quá', () async {
    final id = await newInvoice(11);
    await applyReconcileSuggestions(
      invoiceRepo: app.invoiceRepo,
      paymentRepo: app.paymentRepo,
      selected: [sug(id, 2000000, 2500000, 'phong 101')],
    );
    final inv = (await app.invoiceRepo.getById(id))!;
    expect(inv.paidAmount, 2000000);
    expect(inv.remaining, 0);
  });

  test('HĐ đã được thu đủ giữa chừng -> bỏ qua, không ghi trùng', () async {
    final id = await newInvoice(11);
    await app.paymentRepo.markPaidQuick(id); // chủ nhà thu tay trước
    final n = await applyReconcileSuggestions(
      invoiceRepo: app.invoiceRepo,
      paymentRepo: app.paymentRepo,
      selected: [sug(id, 2000000, 2000000, 'phong 101')],
    );
    expect(n, 0);
    expect((await app.paymentRepo.listByInvoice(id)).length, 1);
  });

  test('gợi ý không có HĐ (none) bị bỏ qua', () async {
    final n = await applyReconcileSuggestions(
      invoiceRepo: app.invoiceRepo,
      paymentRepo: app.paymentRepo,
      selected: [
        const MatchSuggestion(
            txn: BankTxn(amount: 1, content: 'x'),
            candidate: null,
            level: MatchLevel.none,
            reason: '')
      ],
    );
    expect(n, 0);
  });

  test('unpaidInvoicesUpTo: tháng đang xem + tháng trước còn nợ, bỏ đã thu',
      () async {
    final paid = await newInvoice(9);
    await app.paymentRepo.markPaidQuick(paid);
    final debt10 = await newInvoice(10);
    final cur11 = await newInvoice(11);
    await newInvoice(12); // sau tháng đang xem -> không lấy
    final list = await app.unpaidInvoicesUpTo(11, 2026);
    expect(list.map((i) => i.id), [debt10, cur11]);
  });

  group('không ảnh hưởng chức năng cũ', () {
    test('thu tiền tay (markPaidQuick / add / xóa) vẫn như cũ', () async {
      final id = await newInvoice(11);
      await app.paymentRepo.add(Payment(invoiceId: id, amount: 500000));
      var inv = (await app.invoiceRepo.getById(id))!;
      expect(inv.paymentStatus, PaymentStatus.partial);
      await app.paymentRepo.markPaidQuick(id, method: Payment.methodCash);
      inv = (await app.invoiceRepo.getById(id))!;
      expect(inv.paymentStatus, PaymentStatus.paid);
      expect(inv.isPaid, isTrue);
      await app.paymentRepo.deleteByInvoice(id);
      inv = (await app.invoiceRepo.getById(id))!;
      expect(inv.paymentStatus, PaymentStatus.unpaid);
      expect(inv.isPaid, isFalse);
    });

    test('lưu khách KHÔNG có ngày sinh/hộ khẩu vẫn OK (checkIn + update)',
        () async {
      final tid = await app.checkInTenant(
          Tenant(roomId: roomId, fullName: 'Khách cũ', deposit: 100));
      var t = (await app.tenantRepo.getById(tid))!;
      expect(t.birthDate, isNull);
      expect(t.permanentAddress, isNull);
      await app.tenantRepo.update(t.copyWith(notes: 'sửa'));
      t = (await app.tenantRepo.getById(tid))!;
      expect(t.notes, 'sửa');
      expect(t.birthDate, isNull);
    });

    test('khách có ngày sinh/hộ khẩu lưu và đọc lại được', () async {
      final tid = await app.checkInTenant(Tenant(
          roomId: roomId,
          fullName: 'Khách mới',
          birthDate: DateTime(1990, 1, 2),
          permanentAddress: 'Hà Nội'));
      final t = (await app.tenantRepo.getById(tid))!;
      expect(t.birthDate, DateTime(1990, 1, 2));
      expect(t.permanentAddress, 'Hà Nội');
    });
  });

  test('quét lại cùng ảnh: giao dịch thu 1 phần đã ghi KHÔNG bị ghi lần 2', () async {
    final id = await newInvoice(11);
    const t = BankTxn(amount: 500000, content: 'phong 101 T11', time: '01/12 08:30');
    final s1 = MatchSuggestion(
        txn: t,
        candidate: ReconcileCandidate(invoiceId: id, roomNumber: '101', remaining: 2000000),
        level: MatchLevel.partial,
        reason: '');
    expect(await applyReconcileSuggestions(
        invoiceRepo: app.invoiceRepo, paymentRepo: app.paymentRepo, selected: [s1]), 1);

    // Lần quét thứ 2 cùng ảnh: bị lọc trước khi khớp
    final (left, skipped) = await dropAlreadyRecorded(app.paymentRepo, [t]);
    expect(left, isEmpty);
    expect(skipped, 1);
    // Kể cả UI bỏ sót bước lọc, writer vẫn chặn
    expect(await applyReconcileSuggestions(
        invoiceRepo: app.invoiceRepo, paymentRepo: app.paymentRepo, selected: [s1]), 0);
    final inv = (await app.invoiceRepo.getById(id))!;
    expect(inv.paidAmount, 500000);
    expect(inv.remaining, 1500000);
  });

  test('hai giao dịch KHÁC nhau cùng số tiền/nội dung nhưng khác giờ vẫn ghi đủ', () async {
    final id = await newInvoice(11);
    MatchSuggestion s(String time) => MatchSuggestion(
        txn: BankTxn(amount: 500000, content: 'phong 101', time: time),
        candidate: ReconcileCandidate(invoiceId: id, roomNumber: '101', remaining: 2000000),
        level: MatchLevel.partial,
        reason: '');
    expect(await applyReconcileSuggestions(
        invoiceRepo: app.invoiceRepo, paymentRepo: app.paymentRepo,
        selected: [s('01/12 08:30'), s('02/12 09:00')]), 2);
    expect((await app.invoiceRepo.getById(id))!.paidAmount, 1000000);
  });
}
