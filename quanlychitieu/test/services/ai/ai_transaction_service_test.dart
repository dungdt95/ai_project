import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/data/models/category.dart';
import 'package:quanlychitieu/services/ai/ai_client.dart';
import 'package:quanlychitieu/services/ai/ai_transaction_service.dart';
import '../../helpers/fake_ai_client.dart';

const _cats = [
  Category(id: 1, name: 'Ăn uống', type: 'expense', icon: 'x', color: '#000000'),
  Category(id: 2, name: 'Khác', type: 'expense', icon: 'x', color: '#000000'),
  Category(id: 3, name: 'Lương', type: 'income', icon: 'x', color: '#000000'),
  Category(id: 4, name: 'Khác', type: 'income', icon: 'x', color: '#000000'),
];
final _now = DateTime(2026, 12, 3, 10);

void main() {
  group('fallback parser', () {
    test('map JSON hợp lệ, khớp danh mục không phân biệt dấu/hoa thường', () {
      final p = parseAiTransactionJson({
        'amount': 55000,
        'type': 'expense',
        'category_name': 'an uong',
        'date': '2026-12-02',
        'note': 'phở',
      }, _cats, now: _now);
      expect(p.amount, 55000);
      expect(p.categoryId, 1);
      expect(p.date, DateTime(2026, 12, 2));
      expect(p.note, 'phở');
      expect(p.confidence, greaterThanOrEqualTo(0.6));
    });

    test('danh mục không khớp → categoryId null, tên "Khác"', () {
      final p = parseAiTransactionJson(
          {'amount': 10000, 'type': 'income', 'category_name': 'Bitcoin', 'date': '2026-12-03'}, _cats,
          now: _now);
      expect(p.categoryId, isNull);
      expect(p.categoryName, 'Khác');
      expect(p.type, 'income');
    });

    test('số tiền không hợp lệ → badResponse', () {
      for (final bad in [0, -5, 'abc', null, double.nan]) {
        expect(
          () => parseAiTransactionJson({'amount': bad, 'type': 'expense'}, _cats, now: _now),
          throwsA(isA<AiException>().having((e) => e.code, 'code', AiErrorCode.badResponse)),
        );
      }
    });

    test('ngày sai hoặc quá hôm nay + 1 → dùng hôm nay; hôm nay + 1 được giữ', () {
      DateTime dateOf(Object? d) =>
          parseAiTransactionJson({'amount': 1, 'type': 'expense', 'date': d}, _cats, now: _now).date;
      expect(dateOf('2026-12-30'), DateTime(2026, 12, 3));
      expect(dateOf('2026-02-31'), DateTime(2026, 12, 3));
      expect(dateOf('hôm qua'), DateTime(2026, 12, 3));
      expect(dateOf(null), DateTime(2026, 12, 3));
      expect(dateOf('2026-12-04'), DateTime(2026, 12, 4));
    });

    test('aiParseTransaction gửi câu + tên danh mục + ngày; lỗi AI được chuyển tiếp', () async {
      final fake = FakeAiClient(jsonResults: [
        {'amount': 30000, 'type': 'expense', 'category_name': 'Ăn uống', 'date': '2026-12-03'},
      ]);
      final p = await aiParseTransaction(fake, 'cafe 30k', _cats, now: _now);
      expect(p.amount, 30000);
      expect(fake.jsonPrompts.single, allOf(contains('cafe 30k'), contains('Ăn uống'), contains('2026-12-03')));

      final failing = FakeAiClient(jsonResults: [const AiException(AiErrorCode.quota, 'hết')]);
      expect(() => aiParseTransaction(failing, 'x', _cats, now: _now), throwsA(isA<AiException>()));
    });
  });

  group('hóa đơn', () {
    test('map tổng, ngày, danh mục và ghi chú rút gọn', () {
      final r = parseReceiptJson({
        'total': 250000.0,
        'date': '2026-12-01',
        'category_name': 'Ăn uống',
        'items': ['Phở', 'Trà đá', '', 'Bánh', 'Cơm', 'Nem', 'Chè'],
      }, _cats, now: _now);
      expect(r.total, 250000);
      expect(r.date, DateTime(2026, 12, 1));
      expect(r.categoryId, 1);
      expect(r.note, 'Phở, Trà đá, Bánh, Cơm, Nem, ...');
    });

    test('thiếu danh mục/ngày/items → fallback "Khác", hôm nay, ghi chú rỗng', () {
      final r = parseReceiptJson({'total': 1000}, _cats, now: _now);
      expect(r.categoryId, 2);
      expect(r.date, DateTime(2026, 12, 3));
      expect(r.note, isEmpty);
    });

    test('ghi chú dài bị cắt ở 200 ký tự', () {
      final r = parseReceiptJson({
        'total': 1,
        'items': [List.filled(300, 'a').join()],
      }, _cats, now: _now);
      expect(r.note.length, lessThanOrEqualTo(200));
    });

    test('tổng tiền không hợp lệ hoặc items sai kiểu', () {
      expect(() => parseReceiptJson({'total': 0}, _cats, now: _now), throwsA(isA<AiException>()));
      expect(() => parseReceiptJson({'total': null}, _cats, now: _now), throwsA(isA<AiException>()));
      expect(parseReceiptJson({'total': 5, 'items': 'abc'}, _cats, now: _now).note, isEmpty);
    });

    test('aiScanReceipt gửi ảnh cho client', () async {
      final fake = FakeAiClient(jsonResults: [
        {'total': 99000, 'category_name': 'Ăn uống'},
      ]);
      final bytes = Uint8List.fromList([9, 9]);
      final r = await aiScanReceipt(fake, bytes, 'image/jpeg', _cats, now: _now);
      expect(r.total, 99000);
      expect(fake.lastImage, bytes);
    });
  });
}
