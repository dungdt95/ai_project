import 'package:cooking_app/core/utils/meal_time.dart';
import 'package:cooking_app/models/recipe.dart';
import 'package:cooking_app/models/recipe_enums.dart';
import 'package:cooking_app/models/recipe_format_exception.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

void expectInvalid(
  Map<String, Object?> json,
  String path, {
  bool lenient = false,
}) {
  expect(
    () => Recipe.fromJson(json, lenient: lenient),
    throwsA(isA<RecipeFormatException>().having((e) => e.path, 'path', path)),
  );
}

void main() {
  test('round-trip fromJson/toJson giữ quantity null', () {
    final r = Recipe.fromJson(recipeJson());
    expect(r.ingredients[1].quantity, isNull);
    final again = Recipe.fromJson(r.toJson());
    expect(again.toJson(), r.toJson());
    expect(again.totalMinutes, 30);
    expect(again.mealTypes, [MealType.lunch, MealType.dinner]);
  });

  group('từ chối', () {
    test('thiếu hoặc rỗng title', () {
      expectInvalid(recipeJson(overrides: {'title': null}), 'title');
      expectInvalid(recipeJson(overrides: {'title': '   '}), 'title');
    });

    test('ingredients rỗng hoặc toàn tên rỗng', () {
      expectInvalid(recipeJson(overrides: {'ingredients': []}), 'ingredients');
      expectInvalid(
        recipeJson(
          overrides: {
            'ingredients': [
              {'name': ' ', 'quantity': 1, 'unit': 'g'},
            ],
          },
        ),
        'ingredients',
      );
    });

    test('steps rỗng', () {
      expectInvalid(recipeJson(overrides: {'steps': []}), 'steps');
    });

    test('baseServings ngoài 1–20', () {
      expectInvalid(recipeJson(overrides: {'baseServings': 0}), 'baseServings');
      expectInvalid(
        recipeJson(overrides: {'baseServings': 21}),
        'baseServings',
      );
    });

    test('durationSeconds âm hoặc > 6 giờ', () {
      Map<String, Object?> withDuration(int d) => {
        'steps': [
          {'instruction': 'Nấu', 'durationSeconds': d},
        ],
      };
      expectInvalid(
        recipeJson(overrides: withDuration(-1)),
        'steps[0].durationSeconds',
      );
      expectInvalid(
        recipeJson(overrides: withDuration(6 * 3600 + 1)),
        'steps[0].durationSeconds',
      );
      expect(
        Recipe.fromJson(recipeJson(overrides: withDuration(6 * 3600)))
            .steps
            .first
            .durationSeconds,
        21600,
      );
    });

    test('quantity âm hoặc sai kiểu', () {
      expectInvalid(
        recipeJson(
          overrides: {
            'ingredients': [
              {'name': 'Muối', 'quantity': -1, 'unit': 'g'},
            ],
          },
        ),
        'ingredients[0].quantity',
      );
      expectInvalid(
        recipeJson(
          overrides: {
            'ingredients': [
              {'name': 'Muối', 'quantity': 'nhiều', 'unit': 'g'},
            ],
          },
        ),
        'ingredients[0].quantity',
      );
    });

    test('enum lạ ở chế độ nghiêm ngặt', () {
      expectInvalid(recipeJson(overrides: {'category': 'pizza'}), 'category');
      expectInvalid(recipeJson(overrides: {'region': 'x'}), 'region');
      expectInvalid(
        recipeJson(overrides: {'difficulty': 'insane'}),
        'difficulty',
      );
      expectInvalid(
        recipeJson(
          overrides: {
            'mealTypes': ['brunch'],
          },
        ),
        'mealTypes[0]',
      );
    });

    test('kiểu sai trả RecipeFormatException, không TypeError', () {
      expectInvalid(recipeJson(overrides: {'title': 5}), 'title');
      expectInvalid(recipeJson(overrides: {'steps': 'abc'}), 'steps');
      expectInvalid(
        recipeJson(
          overrides: {
            'ingredients': [3],
          },
        ),
        'ingredients[0]',
      );
      expect(
        () => Recipe.fromJson('không phải map'),
        throwsA(isA<RecipeFormatException>()),
      );
      expect(
        () => Recipe.fromJson(null),
        throwsA(isA<RecipeFormatException>()),
      );
    });

    test('thông điệp lỗi bằng tiếng Việt', () {
      try {
        Recipe.fromJson(recipeJson(overrides: {'steps': []}));
        fail('phải ném lỗi');
      } on RecipeFormatException catch (e) {
        expect(e.message, contains('bước'));
      }
    });
  });

  group('tự sửa', () {
    test('đánh lại order 1..n theo thứ tự mảng', () {
      final r = Recipe.fromJson(
        recipeJson(
          overrides: {
            'steps': [
              {'order': 7, 'instruction': 'A'},
              {'order': 7, 'instruction': 'B'},
              {'order': 1, 'instruction': 'C'},
            ],
          },
        ),
      );
      expect(r.steps.map((s) => s.order), [1, 2, 3]);
      expect(r.steps.map((s) => s.instruction), ['A', 'B', 'C']);
    });

    test('cắt khoảng trắng và bỏ nguyên liệu tên rỗng', () {
      final r = Recipe.fromJson(
        recipeJson(
          title: '  Cá kho  ',
          overrides: {
            'ingredients': [
              {'name': '  Cá  ', 'quantity': 1, 'unit': ' kg '},
              {'name': '', 'quantity': 1, 'unit': 'g'},
            ],
          },
        ),
      );
      expect(r.title, 'Cá kho');
      expect(r.ingredients.length, 1);
      expect(r.ingredients.first.name, 'Cá');
      expect(r.ingredients.first.unit, 'kg');
    });
  });

  group('chế độ lenient (AI)', () {
    test('enum lạ map về mặc định', () {
      final r = Recipe.fromJson(
        recipeJson(
          overrides: {
            'category': 'pizza',
            'region': 'x',
            'difficulty': '???',
            'mealTypes': [],
          },
        ),
        lenient: true,
      );
      expect(r.category, RecipeCategory.khac);
      expect(r.region, RecipeRegion.chung);
      expect(r.difficulty, Difficulty.medium);
      expect(r.mealTypes, [MealType.lunch, MealType.dinner]);
    });

    test('mealTypes toàn giá trị lạ -> mặc định lunch/dinner', () {
      final r = Recipe.fromJson(
        recipeJson(
          overrides: {
            'mealTypes': ['brunch'],
          },
        ),
        lenient: true,
      );
      expect(r.mealTypes, [MealType.lunch, MealType.dinner]);
    });

    test('thiếu id được tạo id draft-', () {
      final json = recipeJson()..remove('id');
      expect(Recipe.fromJson(json, lenient: true).id, startsWith('draft-'));
      expect(
        () => Recipe.fromJson(json),
        throwsA(isA<RecipeFormatException>()),
      );
    });

    test('vẫn từ chối lỗi cấu trúc', () {
      expectInvalid(
        recipeJson(overrides: {'steps': []}),
        'steps',
        lenient: true,
      );
      expectInvalid(
        recipeJson(overrides: {'baseServings': 99}),
        'baseServings',
        lenient: true,
      );
    });
  });
}
