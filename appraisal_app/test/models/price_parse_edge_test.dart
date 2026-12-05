import 'package:appraisal_app/core/utils/money_format.dart';
import 'package:appraisal_app/models/price_estimate.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ca biên của parser giá khoan dung (PLAN §4.7) bổ sung cho `price_estimate_test.dart`.
void main() {
  PriceEstimate parse(String json, {String fallback = 'VND'}) =>
      parsePriceEstimate(json, fallbackCurrency: fallback);

  group('chuỗi số có ký hiệu / dấu ngăn', () {
    test(r'"1.200.000đ", "$50", "₫1,200,000", "50 USD"', () {
      expect(parseLooseNumber('1.200.000đ'), 1200000);
      expect(parseLooseNumber(r'$50'), 50);
      expect(parseLooseNumber('₫1,200,000'), 1200000);
      expect(parseLooseNumber('50 USD'), 50);
      expect(parseLooseNumber(r'$1,200.50'), 1200.5);
    });

    test('số khoa học của JSON (không phải chuỗi) được đọc đúng', () {
      final e = parse('{"low": 1.5e5, "high": 2E5}');
      expect(e.low, 150000);
      expect(e.high, 200000);
    });

    test('số rất lớn / vô cực / NaN không làm hỏng parser', () {
      expect(parseLooseNumber(1e308 * 10), isNull);
      expect(parseLooseNumber('9' * 400), isNull); // tràn double thành vô cực
      final big = parse('{"low": 1, "high": 1e18}');
      expect(big.high, 1e18);
      expect(() => formatMoney(big.high, 'VND'), returnsNormally);
    });

    test('"0", "0,0", chuỗi chỉ có dấu → null', () {
      expect(parseLooseNumber('0'), isNull);
      expect(parseLooseNumber('0,0'), isNull);
      expect(parseLooseNumber('.'), isNull);
      expect(parseLooseNumber(',,'), isNull);
    });
  });

  group('hậu tố đơn vị (k / triệu / tr) không được đọc thành số nhỏ sai', () {
    // Lỗi tiềm ẩn: regex gỡ mọi ký tự không phải số nên "400k" → 400 và
    // "1,2 triệu" → 1.2 → AI trả chữ vẫn được lưu thành giá 400 ₫ mà người dùng
    // không hay biết. Chấp nhận: hiểu đúng đơn vị HOẶC từ chối (null → thử lại).
    const cases = <String, num>{
      '400k': 400000,
      '400K': 400000,
      '1,2 triệu': 1200000,
      '1.5tr': 1500000,
      '2 triệu': 2000000,
    };
    cases.forEach((text, expected) {
      test('"$text" → $expected hoặc từ chối, không phải số trần', () {
        expect(parseLooseNumber(text), anyOf(isNull, expected));
      });
    });

    test(
      'low/high có hậu tố k → khoảng giá không bị lưu thành vài trăm đồng',
      () {
        PriceEstimate? e;
        try {
          e = parse('{"currency":"VND","low":"150k","high":"250k"}');
        } on PriceParseException {
          e = null; // từ chối để dịch vụ thử lại là chấp nhận được
        }
        if (e != null) {
          expect(e.low, 150000);
          expect(e.high, 250000);
        }
      },
    );
  });

  group('khoảng giá', () {
    test('low == high giữ nguyên (không đảo, không lỗi)', () {
      final e = parse('{"low":300000,"high":300000}');
      expect(e.low, 300000);
      expect(e.high, 300000);
    });

    test('chỉ có low hoặc chỉ có high → giá cố định', () {
      final a = parse('{"low":120000}');
      expect([a.low, a.high], [120000, 120000]);
      final b = parse('{"high":"90.000"}');
      expect([b.low, b.high], [90000, 90000]);
    });

    test('low = 0 bị coi là thiếu; cả hai = 0 → lỗi', () {
      final a = parse('{"low":0,"high":50000}');
      expect([a.low, a.high], [50000, 50000]);
      expect(
        () => parse('{"low":0,"high":0}'),
        throwsA(isA<PriceParseException>()),
      );
    });

    test('low/high là null, bool, mảng, đối tượng → lỗi', () {
      for (final v in ['null', 'true', '[1]', '{"x":1}', '"abc"']) {
        expect(
          () => parse('{"low":$v,"high":$v}'),
          throwsA(isA<PriceParseException>()),
          reason: v,
        );
      }
    });

    test(
      'khối JSON đầu tiên là ví dụ không hợp lệ → lỗi (khối đầu tiên thắng)',
      () {
        expect(
          () => parse('Ví dụ {"a":1} còn đây: {"low":1,"high":2}'),
          throwsA(isA<PriceParseException>()),
        );
      },
    );

    test('khối lồng nhau thiếu low/high ở cấp ngoài → lỗi', () {
      expect(
        () => parse('{"price":{"low":1,"high":2}}'),
        throwsA(isA<PriceParseException>()),
      );
    });

    test('JSON bị cắt cụt (thiếu ngoặc đóng) → lỗi chứ không ném FormatException thô', () {
      expect(
        () => parse('{"low":1,"high":2'),
        throwsA(isA<PriceParseException>()),
      );
    });

    test('văn bản rỗng / chỉ khoảng trắng → PriceParseException', () {
      expect(() => parse(''), throwsA(isA<PriceParseException>()));
      expect(() => parse('   \n'), throwsA(isA<PriceParseException>()));
    });
  });

  group('tiền tệ', () {
    test('thiếu / null / sai kiểu / rỗng → tiền tệ yêu cầu', () {
      for (final c in ['null', '5', '""', '"   "', '[]']) {
        expect(
          parse('{"currency":$c,"low":1,"high":2}', fallback: 'USD').currency,
          'USD',
          reason: c,
        );
      }
    });

    test('tiền tệ yêu cầu lạ → VND; viết thường được chuẩn hoá', () {
      expect(parse('{"low":1,"high":2}', fallback: 'xyz').currency, 'VND');
      expect(parse('{"low":1,"high":2}', fallback: ' usd ').currency, 'USD');
      expect(parse('{"currency":" usd ","low":1,"high":2}').currency, 'USD');
    });

    test(
      'AI trả tiền tệ khác tiền tệ yêu cầu: giữ nguyên số + mã, không quy đổi',
      () {
        final e = parse(
          '{"currency":"USD","low":50,"high":80}',
          fallback: 'VND',
        );
        expect(e.currency, 'USD');
        expect([e.low, e.high], [50, 80]);
        expect(formatMoney(e.low, e.currency), r'$50');
      },
    );

    test('mã tiền tệ lạ được lưu và hiển thị kèm mã (không giả làm VND)', () {
      final e = PriceEstimate.fromJson({
        'currency': 'eur',
        'low': 1200,
        'high': 1500,
      });
      expect(e.currency, 'EUR');
      expect(formatMoney(e.low, e.currency), '1,200 EUR');
    });

    test('price_json thiếu / rỗng currency → VND', () {
      expect(PriceEstimate.fromJson({'low': 1, 'high': 2}).currency, 'VND');
      expect(
        PriceEstimate.fromJson({'currency': '  ', 'low': 1, 'high': 2})
            .currency,
        'VND',
      );
    });
  });

  group('PriceEstimate.fromJson', () {
    test('low > high trong dữ liệu đã lưu: giữ nguyên (không crash)', () {
      final e = PriceEstimate.fromJson({'low': 9, 'high': 3});
      expect([e.low, e.high], [9, 3]);
    });

    test(
      'skipReason lạ → bị bỏ qua, đọc như giá thường hoặc báo lỗi dữ liệu',
      () {
        expect(
          () => PriceEstimate.fromJson({'skipReason': 'bat-ngo'}),
          throwsA(isA<Exception>()),
        );
        final e = PriceEstimate.fromJson({
          'skipReason': 'bat-ngo',
          'low': 1,
          'high': 2,
        });
        expect(e.isInsufficient, isFalse);
      },
    );

    test(
      'nguồn thiếu title → title rỗng; uri trùng giữ cả hai (dữ liệu đã lưu)',
      () {
        final e = PriceEstimate.fromJson({
          'low': 1,
          'high': 2,
          'sources': [
            {'uri': 'https://a.vn'},
            {'uri': 'https://a.vn', 'title': 'trùng'},
          ],
        });
        expect(e.sources.first.title, '');
        expect(e.sources, hasLength(2));
      },
    );
  });
}
