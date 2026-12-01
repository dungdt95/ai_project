import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/models/invoice.dart';
import 'package:quanlynhatro/utils/invoice_text_formatter.dart';

Invoice _inv({int extra = 0, String? note, String? notes}) => Invoice(
      roomId: 1,
      month: 12,
      year: 2026,
      rentFee: 3000000,
      internetFee: 100000,
      elecOld: 100,
      elecNew: 200,
      waterOld: 10,
      waterNew: 15,
      extraFee: extra,
      extraFeeNote: note,
      notes: notes,
    );

void main() {
  test('đủ các dòng và tổng đúng inv.total', () {
    final inv = _inv(notes: 'Đóng trước ngày 5');
    final t = formatInvoiceText(
      inv: inv,
      roomNumber: '101',
      buildingName: 'Nhà 1',
      tenantName: 'Nguyễn Văn A',
      bankName: 'ACB',
      bankAccount: '658746',
      bankHolder: 'CO HUYEN',
      transferContent: 'Phong 101 T12 2026',
      footer: 'Cảm ơn',
    );
    expect(t, contains('Nhà 1'));
    expect(t, contains('Phòng 101 - Nguyễn Văn A'));
    expect(t, contains('Tiền phòng: 3.000.000đ'));
    expect(t, contains('Mạng internet: 100.000đ'));
    expect(t, contains('Điện: 100 → 200 (100 kWh'));
    expect(t, contains('Nước: 10 → 15 (5 m³'));
    expect(t, contains('TỔNG CỘNG: ${_money(inv.total)}'));
    expect(t, contains('Ghi chú: Đóng trước ngày 5'));
    expect(t, contains('STK: 658746'));
    expect(t, contains('Ngân hàng: ACB'));
    expect(t, contains('Chủ TK: CO HUYEN'));
    expect(t, contains('Nội dung CK: Phong 101 T12 2026'));
    expect(t.trimRight().endsWith('Cảm ơn'), isTrue);
  });

  test('dòng phụ phí/giảm trừ chỉ có khi khác 0', () {
    const base = 'x';
    final none = formatInvoiceText(
        inv: _inv(), roomNumber: '1', buildingName: base);
    expect(none.contains('Phụ phí'), isFalse);
    expect(none.contains('Giảm trừ'), isFalse);

    final plus = _inv(extra: 50000, note: 'Sửa vòi');
    final t1 = formatInvoiceText(inv: plus, roomNumber: '1', buildingName: base);
    expect(t1, contains('Phụ phí (Sửa vòi): 50.000đ'));
    expect(t1, contains('TỔNG CỘNG: ${_money(plus.total)}'));

    final minus = _inv(extra: -20000);
    final t2 =
        formatInvoiceText(inv: minus, roomNumber: '1', buildingName: base);
    expect(t2, contains('Giảm trừ: -20.000đ'));
    expect(t2, contains('TỔNG CỘNG: ${_money(minus.total)}'));
  });

  test('không in STK khi địa điểm không có tài khoản', () {
    final t = formatInvoiceText(
        inv: _inv(), roomNumber: '1', buildingName: 'x', bankName: 'ACB');
    expect(t.contains('STK'), isFalse);
    expect(t.contains('THÔNG TIN THANH TOÁN'), isFalse);
  });

  test('tin nhắc nợ', () {
    final inv = _inv();
    final t = formatReminderText(
        inv: inv,
        roomNumber: '101',
        buildingName: 'Nhà 1',
        tenantName: 'A',
        bankAccount: '658746');
    expect(t, contains('phòng 101'));
    expect(t, contains('Số tiền: ${_money(inv.total)}'));
    expect(t, contains('STK: 658746'));
  });
}

String _money(int v) {
  final s = v.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString() + 'đ';
}
