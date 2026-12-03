import 'package:cooking_app/core/utils/quantity_format.dart';
import 'package:flutter_test/flutter_test.dart';

double? scale(double? q, String unit, int servings, [int base = 4]) =>
    scaleQuantity(
      quantity: q,
      unit: unit,
      servings: servings,
      baseServings: base,
    );

void main() {
  group('scaleQuantity', () {
    test('trứng 2 quả từ 4 lên 6 người -> 3 quả', () {
      expect(scale(2, 'quả', 6), 3);
    });

    test('đơn vị đếm được làm tròn 0,5, tối thiểu 0,5', () {
      expect(scale(1, 'quả', 3), 1); // 0,75 -> 1
      expect(scale(1, 'củ', 1), 0.5); // 0,25 -> tối thiểu 0,5
      expect(scale(1, 'tép', 7), 2); // 1,75 -> 2
    });

    test('g/ml: <20 làm tròn 1, <100 làm tròn 5, còn lại 10', () {
      expect(scale(500, 'g', 2), 250);
      expect(scale(30, 'g', 2), 15); // 15 -> làm tròn 1
      expect(scale(50, 'ml', 3), 40); // 37,5 -> 40 (bước 5)
      expect(scale(350, 'g', 5), 440); // 437,5 -> 440
    });

    test('kg/l giữ 2 chữ số thập phân', () {
      expect(scale(1, 'kg', 3), 0.75);
      expect(scale(1, 'l', 5), 1.25);
    });

    test('thìa làm tròn 0,25', () {
      expect(scale(1, 'thìa canh', 6), 1.5);
      expect(scale(1, 'thìa cà phê', 1), 0.25);
    });

    test('đơn vị khác làm tròn 1 chữ số thập phân', () {
      expect(scale(1, 'nắm', 3), 0.8);
    });

    test('null (vừa đủ) không nhân', () {
      expect(scale(null, 'vừa đủ', 12), isNull);
    });

    test('đúng số người gốc thì giữ nguyên giá trị', () {
      expect(scale(0.3, 'quả', 4), 0.3);
    });
  });

  group('formatQuantity', () {
    test('thìa dùng phân số', () {
      expect(formatQuantity(1.5, 'thìa'), '1½ thìa');
      expect(formatQuantity(0.25, 'thìa cà phê'), '¼ thìa cà phê');
      expect(formatQuantity(2.75, 'thìa canh'), '2¾ thìa canh');
      expect(formatQuantity(2, 'thìa canh'), '2 thìa canh');
    });

    test('g, ml, số nguyên', () {
      expect(formatQuantity(250, 'g'), '250 g');
      expect(formatQuantity(3, 'quả'), '3 quả');
    });

    test('dấu thập phân là dấu phẩy, bỏ số 0 thừa', () {
      expect(formatQuantity(1.5, 'kg'), '1,5 kg');
      expect(formatQuantity(0.75, 'kg'), '0,75 kg');
      expect(formatQuantity(0.5, 'quả'), '0,5 quả');
    });

    test('null giữ nguyên đơn vị', () {
      expect(formatQuantity(null, 'vừa đủ'), 'vừa đủ');
    });

    test('ghép scale + format: 500 g x0,5 = 250 g', () {
      expect(formatQuantity(scale(500, 'g', 2), 'g'), '250 g');
    });
  });
}
