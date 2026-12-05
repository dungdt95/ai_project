import 'package:appraisal_app/core/utils/money_format.dart';
import 'package:appraisal_app/models/json_reader.dart';
import 'package:appraisal_app/models/price_estimate.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parsePriceEstimate', () {
    test('JSON sạch', () {
      final p = parsePriceEstimate(
        '{"currency":"VND","low":150000,"high":250000,"basis":"Áo tương tự bán 150-250k"}',
      );
      expect(p.currency, 'VND');
      expect(p.low, 150000);
      expect(p.high, 250000);
      expect(p.basis, contains('150-250k'));
      expect(p.grounded, isFalse);
    });

    test('có chữ rác trước/sau khối JSON', () {
      final p = parsePriceEstimate(
        'Dưới đây là ước tính: {"currency":"USD","low":10,"high":20,"basis":"x"} Hy vọng giúp ích {không phải json}',
      );
      expect(p.currency, 'USD');
      expect(p.low, 10);
      expect(p.high, 20);
    });

    test('rào ```json', () {
      final p = parsePriceEstimate(
        '```json\n{"currency":"VND","low":100000,"high":200000,"basis":"b"}\n```',
      );
      expect(p.low, 100000);
      expect(p.high, 200000);
    });

    test('ngoặc nhọn trong chuỗi basis không cắt cụt khối', () {
      final p = parsePriceEstimate(
        '{"currency":"VND","low":1,"high":2,"basis":"giá {tham khảo} tại chợ"}',
      );
      expect(p.basis, 'giá {tham khảo} tại chợ');
    });

    test('không có JSON → PriceParseException', () {
      expect(
        () => parsePriceEstimate('Xin lỗi, tôi không biết giá.'),
        throwsA(isA<PriceParseException>()),
      );
    });

    test('khối {…} không phải JSON hợp lệ → PriceParseException', () {
      expect(
        () => parsePriceEstimate('{low: 1, high: 2'),
        throwsA(isA<PriceParseException>()),
      );
      expect(
        () => parsePriceEstimate('{low: 1, high: 2}'),
        throwsA(isA<PriceParseException>()),
      );
    });

    test('low > high thì đảo', () {
      final p = parsePriceEstimate(
        '{"currency":"VND","low":300000,"high":100000,"basis":""}',
      );
      expect(p.low, 100000);
      expect(p.high, 300000);
    });

    test('số âm bị bỏ: còn một cận → dùng làm giá cố định', () {
      final p = parsePriceEstimate('{"low":-50000,"high":120000}');
      expect(p.low, 120000);
      expect(p.high, 120000);
    });

    test('cả hai cận âm / không phải số → lỗi', () {
      expect(
        () => parsePriceEstimate('{"low":-1,"high":-5}'),
        throwsA(isA<PriceParseException>()),
      );
      expect(
        () => parsePriceEstimate('{"low":"abc","high":null}'),
        throwsA(isA<PriceParseException>()),
      );
    });

    test('chuỗi số có dấu chấm ngăn nghìn "1.200.000"', () {
      final p = parsePriceEstimate(
        '{"currency":"VND","low":"1.200.000","high":"1.500.000","basis":"b"}',
      );
      expect(p.low, 1200000);
      expect(p.high, 1500000);
    });

    test('chuỗi số có dấu phẩy ngăn nghìn và ký hiệu tiền', () {
      final p = parsePriceEstimate(
        r'{"currency":"USD","low":"$1,200","high":"1,500 USD"}',
      );
      expect(p.low, 1200);
      expect(p.high, 1500);
    });

    test('thiếu tiền tệ → dùng tiền tệ yêu cầu; tiền tệ AI trả được giữ', () {
      expect(
        parsePriceEstimate(
          '{"low":1,"high":2}',
          fallbackCurrency: 'USD',
        ).currency,
        'USD',
      );
      expect(
        parsePriceEstimate('{"currency":"eur","low":1,"high":2}').currency,
        'EUR',
      );
    });

    test('basis không phải chuỗi → rỗng', () {
      expect(parsePriceEstimate('{"low":1,"high":2,"basis":5}').basis, '');
    });
  });

  group('parseLooseNumber', () {
    test('các dạng thường gặp', () {
      expect(parseLooseNumber(1200), 1200);
      expect(parseLooseNumber('1.200.000'), 1200000);
      expect(parseLooseNumber('1,200,000'), 1200000);
      expect(parseLooseNumber('1.200'), 1200);
      expect(parseLooseNumber('12,5'), 12.5);
      expect(parseLooseNumber('1.234,56'), 1234.56);
      expect(parseLooseNumber('1,234.56'), 1234.56);
      expect(parseLooseNumber(' 150 000 đ '), 150000);
    });

    test('âm, 0, rỗng, NaN, kiểu lạ → null', () {
      expect(parseLooseNumber(-3), isNull);
      expect(parseLooseNumber('-3'), isNull);
      expect(parseLooseNumber(0), isNull);
      expect(parseLooseNumber(''), isNull);
      expect(parseLooseNumber('abc'), isNull);
      expect(parseLooseNumber(double.nan), isNull);
      expect(parseLooseNumber(double.infinity), isNull);
      expect(parseLooseNumber(null), isNull);
      expect(parseLooseNumber(['1']), isNull);
    });
  });

  group('formatMoney / normalizeCurrency', () {
    test('VND dùng dấu chấm ngăn nghìn và ký hiệu ₫', () {
      final s = formatMoney(1200000, 'VND');
      expect(s, contains('1.200.000'));
      expect(s, contains('₫'));
    });

    test('USD và tiền tệ lạ', () {
      expect(formatMoney(1200, 'USD'), r'$1,200');
      expect(formatMoney(12.5, 'usd'), r'$12.50');
      expect(formatMoney(1200, 'EUR'), '1,200 EUR');
      expect(formatMoney(1200, ''), '1,200 VND');
    });

    test('normalizeCurrency: lạ/rỗng → VND', () {
      expect(normalizeCurrency('usd'), 'USD');
      expect(normalizeCurrency(' VND '), 'VND');
      expect(normalizeCurrency('EUR'), 'VND');
      expect(normalizeCurrency(null), 'VND');
    });
  });

  group('PriceEstimate JSON', () {
    test('round-trip có nguồn', () {
      const e = PriceEstimate(
        currency: 'VND',
        low: 100000,
        high: 200000,
        basis: 'b',
        grounded: true,
        sources: [PriceSource(uri: 'https://a.vn/x', title: 'A')],
      );
      final back = PriceEstimate.fromJson(e.toJson());
      expect(back.low, 100000);
      expect(back.high, 200000);
      expect(back.grounded, isTrue);
      expect(back.sources.single.uri, 'https://a.vn/x');
      expect(back.isInsufficient, isFalse);
    });

    test('"chưa đủ cơ sở" round-trip', () {
      final back = PriceEstimate.fromJson(
        const PriceEstimate.insufficient(PriceSkipReason.likelyFake).toJson(),
      );
      expect(back.isInsufficient, isTrue);
      expect(back.skipReason, PriceSkipReason.likelyFake);
    });

    test('dữ liệu hỏng → DataFormatException tiếng Việt', () {
      expect(
        () => PriceEstimate.fromJson({'currency': 'VND'}),
        throwsA(isA<DataFormatException>()),
      );
      expect(
        () => PriceEstimate.fromJson('chuỗi'),
        throwsA(isA<DataFormatException>()),
      );
    });

    test('nguồn sai kiểu bị bỏ qua', () {
      final e = PriceEstimate.fromJson({
        'low': 1,
        'high': 2,
        'sources': [
          {'uri': 5},
          'x',
          {'uri': 'https://ok.vn'},
        ],
      });
      expect(e.sources.map((s) => s.uri), ['https://ok.vn']);
    });
  });
}
