import 'package:appraisal_app/core/utils/money_format.dart';
import 'package:appraisal_app/models/price_estimate.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('hậu tố đơn vị', () {
    test('k / nghìn / ngàn ×1.000, không phân biệt hoa thường', () {
      for (final s in ['150k', '150K', '150 nghìn', '150 NGÀN', '150 Ngàn']) {
        expect(parseLooseNumber(s), 150000, reason: s);
      }
    });

    test('tr / triệu ×1.000.000; số thập phân trước hậu tố', () {
      expect(parseLooseNumber('2tr'), 2000000);
      expect(parseLooseNumber('2 Triệu'), 2000000);
      expect(parseLooseNumber('1,2 triệu'), 1200000);
      expect(parseLooseNumber('1.5tr'), 1500000);
      expect(parseLooseNumber('1.5TR'), 1500000);
    });

    test('tỷ / tỉ ×1.000.000.000', () {
      expect(parseLooseNumber('1 tỷ'), 1000000000);
      expect(parseLooseNumber('2,5 Tỉ'), 2500000000);
    });

    test('kèm ký hiệu tiền sau hậu tố', () {
      expect(parseLooseNumber('150k đ'), 150000);
      expect(parseLooseNumber('1,2 triệu VNĐ'), 1200000);
      expect(parseLooseNumber(r'$2k'), 2000);
    });

    test('hậu tố lạ → null; âm / không có số vẫn null', () {
      for (final s in ['150abc', '12 xyz', '5 m', 'k', 'triệu', '-2tr']) {
        expect(parseLooseNumber(s), isNull, reason: s);
      }
    });

    test('không có hậu tố: hành vi cũ giữ nguyên', () {
      expect(parseLooseNumber('1.200.000'), 1200000);
      expect(parseLooseNumber('1.200'), 1200);
      expect(parseLooseNumber('12,5'), 12.5);
    });

    test('parser giá hiểu hậu tố trong low/high', () {
      final p = parsePriceEstimate('{"low":"150k","high":"1,2 triệu"}');
      expect(p.low, 150000);
      expect(p.high, 1200000);
    });
  });

  group('tiền tệ đồng nghĩa + nguồn đã lưu', () {
    test('normalizeCurrency', () {
      for (final c in ['VNĐ', 'vnd', 'đ', '₫', ' Đồng ']) {
        expect(normalizeCurrency(c), 'VND', reason: c);
      }
      for (final c in [r'$', 'usd', 'USD']) {
        expect(normalizeCurrency(c), 'USD', reason: c);
      }
      expect(normalizeCurrency('EUR'), 'VND');
    });

    test('AI trả "VNĐ" / dấu đô la được chuẩn hoá, mã lạ giữ nguyên', () {
      expect(parsePriceEstimate('{"currency":"VNĐ","low":1}').currency, 'VND');
      expect(parsePriceEstimate(r'{"currency":"$","low":1}').currency, 'USD');
      expect(parsePriceEstimate('{"currency":"eur","low":1}').currency, 'EUR');
    });

    test('fromJson lọc nguồn không phải http/https có host', () {
      final e = PriceEstimate.fromJson({
        'low': 1,
        'high': 2,
        'sources': [
          {'uri': 'javascript:alert(1)'},
          {'uri': 'file:///etc/passwd'},
          {'uri': 'ftp://x.vn'},
          {'uri': 'https:///khong-host'},
          {'uri': ' https://ok.vn/a '},
          {'uri': 'http://ok2.vn'},
        ],
      });
      expect(e.sources.map((s) => s.uri), ['https://ok.vn/a', 'http://ok2.vn']);
    });
  });
}
