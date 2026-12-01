import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/models/invoice.dart';

Invoice _inv({int rent = 1000000, int paid = 0, int? carried, int extra = 0}) =>
    Invoice(
      id: 1,
      roomId: 1,
      month: 11,
      year: 2026,
      rentFee: rent,
      extraFee: extra,
      paidAmount: paid,
      debtCarriedTo: carried,
    );

void main() {
  test('chưa thu / thu 1 phần → còn phải thu (hiện QR)', () {
    expect(_inv().needsPayment, isTrue);
    expect(_inv(paid: 400000).needsPayment, isTrue);
    expect(_inv(paid: 400000).paymentStatus, PaymentStatus.partial);
  });

  test('đã thu đủ → KHÔNG hiện QR (tránh khách trả lần 2)', () {
    final i = _inv(paid: 1000000);
    expect(i.paymentStatus, PaymentStatus.paid);
    expect(i.needsPayment, isFalse);
  });

  test('đã kết chuyển nợ sang HĐ sau → KHÔNG hiện QR dù còn thiếu', () {
    final i = _inv(paid: 500000, carried: 2);
    expect(i.remaining, 500000);
    expect(i.paymentStatus, PaymentStatus.carried);
    expect(invoiceNeedsPayment(i), isFalse);
  });

  test('HĐ tổng 0 (giảm trừ hết) coi như đã thu, không kẹt "Chưa thu"', () {
    final i = _inv(rent: 300000, extra: -300000);
    expect(i.amountDue, 0);
    expect(i.paymentStatus, PaymentStatus.paid);
    expect(i.needsPayment, isFalse);
  });
}
