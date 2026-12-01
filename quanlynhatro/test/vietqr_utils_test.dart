import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/models/location.dart';
import 'package:quanlynhatro/utils/vietqr_utils.dart';

void main() {
  group('removeVietnameseDiacritics', () {
    test('bỏ dấu chữ thường và hoa', () {
      expect(
          removeVietnameseDiacritics('Nguyễn Thị Hương'), 'Nguyen Thi Huong');
      expect(removeVietnameseDiacritics('Đường Điện Biên'), 'Duong Dien Bien');
      expect(removeVietnameseDiacritics('đ Đ'), 'd D');
      expect(
          removeVietnameseDiacritics(
              'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹ'),
          'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyy');
      expect(
          removeVietnameseDiacritics(
              'ÀÁẠẢÃÂẦẤẬẨẪĂẰẮẶẲẴÈÉẸẺẼÊỀẾỆỂỄÌÍỊỈĨÒÓỌỎÕÔỒỐỘỔỖƠỜỚỢỞỠÙÚỤỦŨƯỪỨỰỬỮỲÝỴỶỸ'),
          'AAAAAAAAAAAAAAAAAEEEEEEEEEEEIIIIIOOOOOOOOOOOOOOOOOUUUUUUUUUUUYYYYY');
    });

    test('giữ nguyên ký tự ASCII/số/ký hiệu', () {
      expect(removeVietnameseDiacritics('Phong 101 - T12/2026'),
          'Phong 101 - T12/2026');
    });
  });

  group('findBankByName', () {
    test('không phân biệt hoa thường/khoảng trắng', () {
      expect(findBankByName('acb')?.bin, '970416');
      expect(findBankByName('  ACB ')?.bin, '970416');
      expect(findBankByName('vietinbank')?.bin, '970415');
      expect(findBankByName('TECHCOMBANK')?.bin, '970407');
    });

    test('không khớp -> null', () {
      expect(findBankByName(null), isNull);
      expect(findBankByName(''), isNull);
      expect(findBankByName('Ngân hàng lạ'), isNull);
    });

    test('danh sách ngân hàng hợp lệ', () {
      expect(kVietBanks.length, 15);
      expect(kVietBanks.map((b) => b.bin).toSet().length, 15);
      for (final b in kVietBanks) {
        expect(b.bin, matches(RegExp(r'^970\d{3}$')));
        expect(findBankByName(b.shortName)?.bin, b.bin);
      }
    });
  });

  group('sanitize / template', () {
    test('sanitize bỏ dấu, ký tự lạ, gộp khoảng trắng, cắt <= 25', () {
      expect(sanitizeTransferContent('  Phòng   101 - T12/2026 '),
          'Phong 101 T12 2026');
      expect(sanitizeTransferContent('Tiền nhà phòng 101 tháng 12 năm 2026 đợt 1').length,
          lessThanOrEqualTo(25));
      expect(sanitizeTransferContent('Tiền nhà phòng 101 tháng 12 năm 2026'),
          'Tien nha phong 101 thang');
    });

    test('buildTransferContent thay [PHONG] và [THANG]', () {
      expect(buildTransferContent('Phòng [PHONG] [THANG]', '101', 12, 2026),
          'Phòng 101 T12 2026');
    });
  });

  group('CRC16 & payload', () {
    test('CRC16-CCITT-FALSE của 123456789 = 29B1', () {
      expect(crc16Ccitt('123456789'), '29B1');
    });

    // Parse TLV phẳng.
    Map<String, String> parseTlv(String s) {
      final m = <String, String>{};
      var i = 0;
      while (i < s.length) {
        final id = s.substring(i, i + 2);
        final len = int.parse(s.substring(i + 2, i + 4));
        m[id] = s.substring(i + 4, i + 4 + len);
        i += 4 + len;
      }
      expect(i, s.length, reason: 'độ dài các trường phải khớp tuyệt đối');
      return m;
    }

    test('payload có đủ trường và CRC khớp', () {
      final p = buildVietQrPayload(
        bankBin: '970416',
        accountNumber: '658746',
        amount: 3500000,
        description: 'Phòng 101 T12 2026',
      );
      final top = parseTlv(p);
      expect(top['00'], '01');
      expect(top['01'], '12');
      final f38 = parseTlv(top['38']!);
      expect(f38['00'], 'A000000727');
      final f3801 = parseTlv(f38['01']!);
      expect(f3801['00'], '970416');
      expect(f3801['01'], '658746');
      expect(f38['02'], 'QRIBFTTA');
      expect(top['53'], '704');
      expect(top['54'], '3500000');
      expect(top['58'], 'VN');
      expect(parseTlv(top['62']!)['08'], 'Phong 101 T12 2026');
      expect(top['63'], matches(RegExp(r'^[0-9A-F]{4}$')));
      final body = p.substring(0, p.length - 4);
      expect(body.endsWith('6304'), isTrue);
      expect(top['63'], crc16Ccitt(body));
    });

    test('amount <= 0: không có trường 54, 01 = 11', () {
      final p = buildVietQrPayload(
          bankBin: '970416', accountNumber: '658746', amount: 0, description: 'x');
      final top = parseTlv(p);
      expect(top.containsKey('54'), isFalse);
      expect(top['01'], '11');
    });

    test('description có dấu & dài bị sanitize <= 25', () {
      final p = buildVietQrPayload(
        bankBin: '970416',
        accountNumber: '658746',
        amount: 1000,
        description: 'Tiền nhà phòng 101 tháng 12 năm 2026',
      );
      final desc = parseTlv(parseTlv(p)['62']!)['08']!;
      expect(desc.length, lessThanOrEqualTo(25));
      expect(desc, matches(RegExp(r'^[A-Za-z0-9 ]+$')));
    });
  });

  group('resolvePaymentInfo / resolveBankBin', () {
    test('location có STK -> dùng đúng STK đó', () {
      const loc = Location(
          name: 'Nhà 2',
          bankName: 'MB',
          bankAccount: ' 123456 ',
          bankHolder: 'NGUYEN VAN A');
      final info = resolvePaymentInfo(loc)!;
      expect(info.accountNumber, '123456');
      expect(info.bankBin, '970422');
      expect(info.holder, 'NGUYEN VAN A');
      expect(info.canBuildQr, isTrue);
    });

    test('bankBin ưu tiên hơn tra theo tên', () {
      const loc = Location(
          name: 'x', bankName: 'ACB', bankBin: '970999', bankAccount: '1');
      expect(resolveBankBin(loc), '970999');
    });

    test('location không có STK -> null (không fallback)', () {
      expect(resolvePaymentInfo(const Location(name: 'Nhà 2', bankName: 'ACB')),
          isNull);
      expect(
          resolvePaymentInfo(const Location(name: 'x', bankAccount: '  ')), isNull);
      expect(resolvePaymentInfo(null), isNull);
    });

    test('không xác định được BIN -> không dựng được QR', () {
      const loc = Location(name: 'x', bankName: 'Ngân hàng lạ', bankAccount: '1');
      final info = resolvePaymentInfo(loc)!;
      expect(info.bankBin, isNull);
      expect(info.canBuildQr, isFalse);
    });
  });

  group('isDefaultStaticQrAccount', () {
    test('dia diem chua co STK -> false (khong hien QR nha 1)', () {
      expect(isDefaultStaticQrAccount(const Location(name: 'Nha 2')), isFalse);
      expect(isDefaultStaticQrAccount(null), isFalse);
    });
    test('STK khac -> false', () {
      expect(isDefaultStaticQrAccount(const Location(name: 'Nha 2', bankName: 'VCB', bankAccount: '123456')), isFalse);
    });
    test('ACB 658746 -> true; cung STK nhung ngan hang khac -> false', () {
      expect(isDefaultStaticQrAccount(const Location(name: 'Nha 1', bankName: 'ACB', bankAccount: '658746')), isTrue);
      expect(isDefaultStaticQrAccount(const Location(name: 'X', bankName: 'VCB', bankAccount: '658746')), isFalse);
    });
  });
}
