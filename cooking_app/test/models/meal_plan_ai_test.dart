import 'dart:convert';

import 'package:cooking_app/core/utils/meal_time.dart';
import 'package:cooking_app/models/meal_plan_ai.dart';
import 'package:cooking_app/models/recipe.dart';
import 'package:cooking_app/models/recipe_format_exception.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

Recipe r(String id, String category) =>
    testRecipe(id: id, title: id, overrides: {'category': category});

AiPlanSlot slot(String date, String meal, String id) =>
    AiPlanSlot(date: date, meal: meal, recipeId: id, reason: 'lý do');

final start = DateTime(2026, 12, 3);
final library = [
  r('m1', 'man'),
  r('m2', 'xao'),
  r('c1', 'canh'),
  r('s1', 'sang'),
  r('t1', 'trang_mieng'),
];
const lunchDinner = {MealType.lunch, MealType.dinner};

MealPlanFilterResult run(
  List<AiPlanSlot> slots, {
  int days = 2,
  Set<MealType> meals = lunchDinner,
  List<Recipe>? lib,
}) => filterAiPlan(
  slots: slots,
  library: lib ?? library,
  start: start,
  days: days,
  meals: meals,
);

void main() {
  group('parseAiPlan', () {
    test('nhận {plan:[...]} và mảng trần, bỏ phần tử sai kiểu', () {
      final json = jsonDecode(
        jsonEncode({
          'plan': [
            {
              'date': '2026-12-03',
              'meal': 'Lunch',
              'recipeId': 'm1',
              'reason': 'ok',
            },
            {'date': 5, 'meal': 'lunch', 'recipeId': 'm1'},
            'rác',
            {'date': '2026-12-03', 'meal': 'dinner', 'recipeId': 'c1'},
          ],
        }),
      );
      final slots = parseAiPlan(json);
      expect(slots.length, 2);
      expect(slots.first.meal, 'lunch');
      expect(slots.last.reason, '');
      expect(parseAiPlan((json as Map)['plan']).length, 2);
    });

    test('cấu trúc gốc sai → RecipeFormatException', () {
      expect(() => parseAiPlan('x'), throwsA(isA<RecipeFormatException>()));
      expect(
        () => parseAiPlan({'plan': 3}),
        throwsA(isA<RecipeFormatException>()),
      );
      expect(() => parseAiPlan(null), throwsA(isA<RecipeFormatException>()));
    });
  });

  group('filterAiPlan', () {
    test('giữ ô hợp lệ, sắp theo ngày rồi bữa', () {
      final res = run([
        slot('2026-12-04', 'dinner', 'm2'),
        slot('2026-12-03', 'dinner', 'c1'),
        slot('2026-12-03', 'lunch', 'm1'),
        slot('2026-12-03', 'dinner', 'm2'),
        slot('2026-12-04', 'lunch', 'm1'),
        slot('2026-12-04', 'lunch', 'c1'),
      ]);
      expect(res.dropped, 0);
      expect(res.picks.map((p) => '${p.date} ${p.meal.code} ${p.recipe.id}'), [
        '2026-12-03 lunch m1',
        '2026-12-03 dinner c1',
        '2026-12-03 dinner m2',
        '2026-12-04 lunch m1',
        '2026-12-04 lunch c1',
        '2026-12-04 dinner m2',
      ]);
      expect(res.expectedSlots, 4);
      expect(res.filledSlots, 4);
      expect(res.enoughFilled, isTrue);
    });

    test('bỏ id không tồn tại, ngày ngoài khoảng/sai định dạng, bữa lạ hoặc không yêu cầu', () {
      final res = run([
        slot('2026-12-03', 'lunch', 'ma-la'),
        slot('2026-12-05', 'lunch', 'm1'), // ngoài 2 ngày
        slot('2026-12-02', 'lunch', 'm1'), // trước khoảng
        slot('03/12/2026', 'lunch', 'm1'),
        slot('2026-12-03', 'brunch', 'm1'),
        slot('2026-12-03', 'breakfast', 's1'), // không yêu cầu bữa sáng
        slot('2026-12-03', 'lunch', 'm1'),
      ]);
      expect(res.picks.length, 1);
      expect(res.dropped, 6);
    });

    test('bỏ món trùng trong cùng ngày nhưng cho phép khác ngày', () {
      final res = run([
        slot('2026-12-03', 'lunch', 'm1'),
        slot('2026-12-03', 'dinner', 'm1'), // trùng trong ngày
        slot('2026-12-03', 'dinner', 'm2'),
        slot('2026-12-04', 'lunch', 'm1'), // khác ngày: được
      ]);
      expect(res.picks.map((p) => '${p.date} ${p.recipe.id}'), [
        '2026-12-03 m1',
        '2026-12-03 m2',
        '2026-12-04 m1',
      ]);
      expect(res.dropped, 1);
    });

    test(
      'ô trưa/tối không có món mặn/canh/xào bị bỏ khi thư viện có món như vậy',
      () {
        final res = run([
          slot('2026-12-03', 'lunch', 't1'),
          slot('2026-12-03', 'dinner', 'm1'),
          slot('2026-12-03', 'dinner', 's1'),
        ], days: 1);
        expect(res.picks.map((p) => '${p.meal.code} ${p.recipe.id}'), [
          'dinner m1',
          'dinner s1',
        ]);
        expect(res.dropped, 1);
      },
    );

    test('thư viện không có món mặn nào thì không áp quy tắc món mặn', () {
      final lib = [r('s1', 'sang'), r('t1', 'trang_mieng')];
      final res = run([slot('2026-12-03', 'lunch', 't1')], days: 1, lib: lib);
      expect(res.picks.length, 1);
    });

    test('bữa sáng không bị buộc phải có món mặn', () {
      final res = run(
        [slot('2026-12-03', 'breakfast', 's1')],
        days: 1,
        meals: {MealType.breakfast},
      );
      expect(res.picks.length, 1);
    });

    test('tối đa $maxDishesPerSlot món mỗi ô', () {
      final lib = [for (var i = 0; i < 7; i++) r('m$i', 'man')];
      final res = run(
        [for (var i = 0; i < 7; i++) slot('2026-12-03', 'lunch', 'm$i')],
        days: 1,
        meals: {MealType.lunch},
        lib: lib,
      );
      expect(res.picks.length, maxDishesPerSlot);
      expect(res.dropped, 3);
    });

    test('dưới 50% số ô hợp lệ → enoughFilled = false; rỗng cũng vậy', () {
      final few = run([slot('2026-12-03', 'lunch', 'm1')], days: 3);
      expect(few.expectedSlots, 6);
      expect(few.filledSlots, 1);
      expect(few.enoughFilled, isFalse);
      expect(run(const []).enoughFilled, isFalse);
      final half = run([
        slot('2026-12-03', 'lunch', 'm1'),
        slot('2026-12-03', 'dinner', 'm2'),
      ]);
      expect(half.enoughFilled, isTrue); // 2/4 = 50%
    });

    test('qua cuối năm: khoảng ngày tính đúng', () {
      final res = filterAiPlan(
        slots: [
          slot('2026-12-31', 'lunch', 'm1'),
          slot('2027-01-01', 'lunch', 'm1'),
          slot('2027-01-02', 'lunch', 'm1'),
        ],
        library: library,
        start: DateTime(2026, 12, 31),
        days: 2,
        meals: {MealType.lunch},
      );
      expect(res.picks.map((p) => p.date), ['2026-12-31', '2027-01-01']);
    });
  });

  test(
    'buildPlanCatalog chỉ gồm 5 trường rút gọn, không có nguyên liệu/bước',
    () {
      final cat = buildPlanCatalog([r('m1', 'man')]);
      expect(cat.single.keys.toSet(), {
        'id',
        'title',
        'category',
        'totalMinutes',
        'mealTypes',
      });
      expect(cat.single['mealTypes'], ['lunch', 'dinner']);
      final many = buildPlanCatalog([
        for (var i = 0; i < 400; i++) r('m$i', 'man'),
      ]);
      expect(many.length, maxCatalogRecipes);
    },
  );
}
