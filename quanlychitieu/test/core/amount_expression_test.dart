import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/core/utils/amount_expression.dart';
import 'package:quanlychitieu/core/utils/formatters.dart';

void main() {
  group('evaluateAmountExpression', () {
    test('số thường và dấu chấm ngăn cách nghìn', () {
      expect(evaluateAmountExpression('50000'), 50000);
      expect(evaluateAmountExpression('1.500.000'), 1500000);
      expect(evaluateAmountExpression('2.000'), 2000);
    });

    test('dấu chấm không theo nhóm 3 chữ số là thập phân (giống ô nhập nhanh)', () {
      expect(evaluateAmountExpression('1.5tr'), 1500000);
      expect(evaluateAmountExpression('2.5k'), 2500);
      expect(evaluateAmountExpression('1.500k'), 1500000);
      expect(evaluateAmountExpression('1.5.2'), isNull);
      expect(evaluateAmountExpression('1.5,2'), isNull);
    });

    test('hậu tố k và tr (không phân biệt hoa thường), dấu phẩy thập phân', () {
      expect(evaluateAmountExpression('50k'), 50000);
      expect(evaluateAmountExpression('2tr'), 2000000);
      expect(evaluateAmountExpression('1,5tr'), 1500000);
      expect(evaluateAmountExpression('2K+1TR'), 1002000);
    });

    test('cộng trừ', () {
      expect(evaluateAmountExpression('50k+20k'), 70000);
      expect(evaluateAmountExpression('1tr − 200k'), 800000);
      expect(evaluateAmountExpression('1tr-200k'), 800000);
    });

    test('nhân chia được ưu tiên hơn cộng trừ', () {
      expect(evaluateAmountExpression('10k+5k×2'), 20000);
      expect(evaluateAmountExpression('100k+300k÷3'), 200000);
      expect(evaluateAmountExpression('2*3*10k'), 60000);
      expect(evaluateAmountExpression('1tr/4+10k'), 260000);
    });

    test('chia cho 0, rỗng, sai cú pháp → null', () {
      expect(evaluateAmountExpression('5k÷0'), isNull);
      expect(evaluateAmountExpression(''), isNull);
      expect(evaluateAmountExpression('   '), isNull);
      expect(evaluateAmountExpression('abc'), isNull);
      expect(evaluateAmountExpression('50k+'), isNull);
      expect(evaluateAmountExpression('+50k'), isNull);
      expect(evaluateAmountExpression('5k++3k'), isNull);
    });

    test('kết quả ≤ 0 → null', () {
      expect(evaluateAmountExpression('0'), isNull);
      expect(evaluateAmountExpression('10k-10k'), isNull);
      expect(evaluateAmountExpression('10k-20k'), isNull);
    });
  });

  group('formatCompact', () {
    test('dưới 1.000 giữ nguyên', () {
      expect(formatCompact(0), '0');
      expect(formatCompact(950), '950');
    });

    test('nghìn, triệu, tỷ', () {
      expect(formatCompact(500000), '500k');
      expect(formatCompact(1500), '1,5k');
      expect(formatCompact(5000000), '5tr');
      expect(formatCompact(2500000), '2,5tr');
      expect(formatCompact(1200000000), '1,2 tỷ');
      expect(formatCompact(3000000000), '3 tỷ');
    });

    test('làm tròn sát biên lên đơn vị lớn hơn', () {
      expect(formatCompact(999950), '1tr');
      expect(formatCompact(999960000), '1 tỷ');
      expect(formatCompact(999.96), '1k');
    });

    test('số âm', () {
      expect(formatCompact(-500000), '-500k');
    });
  });
}
