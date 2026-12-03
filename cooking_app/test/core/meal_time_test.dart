import 'package:cooking_app/core/utils/meal_time.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

void main() {
  test('chọn buổi theo giờ (5–10 sáng, 10–14 trưa, còn lại tối)', () {
    expect(mealForHour(5), MealType.breakfast);
    expect(mealForHour(9), MealType.breakfast);
    expect(mealForHour(10), MealType.lunch);
    expect(mealForHour(13), MealType.lunch);
    expect(mealForHour(14), MealType.dinner);
    expect(mealForHour(23), MealType.dinner);
    expect(mealForHour(0), MealType.dinner);
    expect(mealForHour(4), MealType.dinner);
  });

  test('lấy giờ qua Clock giả', () {
    final clock = FakeClock(DateTime(2026, 12, 3, 7, 30));
    expect(mealForHour(clock.now().hour), MealType.breakfast);
    clock.advance(const Duration(hours: 5));
    expect(mealForHour(clock.now().hour), MealType.lunch);
  });
}
