import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/core/utils/budget_level.dart';

void main() {
  group('budgetLevel', () {
    test('ngưỡng 80% và 100%', () {
      expect(budgetLevel(0, 1000), BudgetLevel.ok);
      expect(budgetLevel(799, 1000), BudgetLevel.ok);
      expect(budgetLevel(800, 1000), BudgetLevel.warning);
      expect(budgetLevel(999, 1000), BudgetLevel.warning);
      expect(budgetLevel(1000, 1000), BudgetLevel.over);
      expect(budgetLevel(5000, 1000), BudgetLevel.over);
    });

    test('Ăn uống 3tr, chi 2,6tr → vàng 86%', () {
      expect(budgetLevel(2.6e6, 3e6), BudgetLevel.warning);
      expect((budgetRatio(2.6e6, 3e6) * 100).floor(), 86);
    });

    test('hạn mức <= 0 xử lý an toàn, không chia cho 0', () {
      expect(budgetLevel(100, 0), BudgetLevel.ok);
      expect(budgetLevel(100, -5), BudgetLevel.ok);
      expect(budgetRatio(100, 0), 0);
    });
  });

  group('crossedLevel', () {
    test('chỉ báo khi vừa vượt qua ngưỡng', () {
      expect(crossedLevel(700, 850, 1000), BudgetLevel.warning);
      expect(crossedLevel(850, 1050, 1000), BudgetLevel.over);
      expect(crossedLevel(100, 200, 1000), isNull);
      expect(crossedLevel(850, 900, 1000), isNull);
      expect(crossedLevel(1050, 1200, 1000), isNull);
    });

    test('qua cả hai ngưỡng cùng lúc → báo 100%', () {
      expect(crossedLevel(100, 1100, 1000), BudgetLevel.over);
    });

    test('hạn mức không hợp lệ → không báo', () {
      expect(crossedLevel(0, 500, 0), isNull);
    });
  });
}
