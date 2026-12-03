import 'package:cooking_app/core/database/app_database.dart';
import 'package:cooking_app/data/recipe_repository.dart';
import 'package:cooking_app/core/utils/meal_time.dart';
import 'package:cooking_app/models/recipe.dart';
import 'package:cooking_app/models/recipe_enums.dart';
import 'package:cooking_app/models/recipe_format_exception.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';

Recipe recipe(
  String id,
  String title, {
  List<String> ingredients = const ['Muối'],
  Map<String, Object?> o = const {},
}) => Recipe.fromJson(
  recipeJson(
    id: id,
    title: title,
    overrides: {
      'ingredients': [
        for (final n in ingredients) {'name': n, 'quantity': 1, 'unit': 'g'},
      ],
      ...o,
    },
  ),
);

void main() {
  sqfliteFfiInit();

  late AppDatabase db;
  late RecipeRepository repo;
  late FakeClock clock;

  setUp(() async {
    clock = FakeClock(DateTime(2026, 12, 3, 12));
    db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    repo = RecipeRepository(db, clock);
    await repo.syncBuiltin([
      recipe(
        'builtin-ca-kho',
        'Cá kho tộ',
        ingredients: ['Cá lóc', 'Nước mắm'],
      ),
      recipe(
        'builtin-canh-trung',
        'Canh cà chua trứng',
        ingredients: ['Cà chua', 'Trứng gà'],
        o: {
          'prepTimeMinutes': 5,
          'cookTimeMinutes': 10,
          'mealTypes': ['breakfast'],
        },
      ),
      recipe(
        'builtin-suon',
        'Sườn rim',
        ingredients: ['Sườn non'],
        o: {'difficulty': 'hard', 'prepTimeMinutes': 30, 'cookTimeMinutes': 60},
      ),
    ]);
  });

  tearDown(() => db.close());

  test('tìm "ca kho" ra Cá kho tộ (không dấu)', () async {
    final r = await repo.query(const RecipeQuery(text: 'ca kho'));
    expect(r.map((e) => e.title), ['Cá kho tộ']);
  });

  test('tìm theo nguyên liệu "trung" ra món có trứng', () async {
    final r = await repo.query(const RecipeQuery(text: 'trung'));
    expect(r.map((e) => e.id), ['builtin-canh-trung']);
  });

  test('từ khoá nhiều từ là AND; ký tự % không phá truy vấn', () async {
    expect(await repo.query(const RecipeQuery(text: 'ca tuoi')), isEmpty);
    expect(await repo.query(const RecipeQuery(text: '%')), isEmpty);
    expect(
      await repo.query(const RecipeQuery(text: "'; DROP TABLE recipes; --")),
      isEmpty,
    );
    expect(await repo.count(), 3);
  });

  test('lọc thời gian, độ khó, bữa ăn, nguồn', () async {
    expect(
      (await repo.query(const RecipeQuery(maxMinutes: 15))).map((e) => e.id),
      ['builtin-canh-trung'],
    );
    expect(
      (await repo.query(const RecipeQuery(difficulty: Difficulty.hard)))
          .map((e) => e.id),
      ['builtin-suon'],
    );
    expect(
      (await repo.query(const RecipeQuery(mealType: MealType.breakfast)))
          .map((e) => e.id),
      ['builtin-canh-trung'],
    );
    expect(
      (await repo.query(const RecipeQuery(mealType: MealType.dinner))).length,
      2,
    );
    expect(
      await repo.query(const RecipeQuery(source: RecipeSource.aiSaved)),
      isEmpty,
    );
  });

  test('yêu thích: lưu DB và lọc được', () async {
    await repo.setFavorite('builtin-ca-kho', true);
    final fav = await repo.query(const RecipeQuery(favoritesOnly: true));
    expect(fav.map((e) => e.id), ['builtin-ca-kho']);
    expect(fav.single.isFavorite, isTrue);
    expect((await repo.getById('builtin-suon'))!.isFavorite, isFalse);
    await repo.setFavorite('builtin-ca-kho', false);
    expect(await repo.query(const RecipeQuery(favoritesOnly: true)), isEmpty);
  });

  test('getById: không có -> null; có -> đủ dữ liệu', () async {
    expect(await repo.getById('khong-ton-tai'), isNull);
    final r = await repo.getById('builtin-ca-kho');
    expect(r!.ingredients.length, 2);
    expect(r.steps, isNotEmpty);
  });

  test(
    'save món ai_saved, cập nhật lại không nhân đôi; từ chối source builtin',
    () async {
      final ai = recipe('draft-1', 'Món AI', o: {'source': 'ai_saved'});
      await repo.save(ai);
      await repo.save(ai);
      expect(await repo.count(), 4);
      expect(
        (await repo.query(const RecipeQuery(source: RecipeSource.aiSaved)))
            .single
            .title,
        'Món AI',
      );
      expect(
        () => repo.save(recipe('x', 'Y')),
        throwsA(isA<RecipeFormatException>()),
      );
    },
  );

  test(
    'save món ai_saved trùng id món builtin -> từ chối, builtin giữ nguyên',
    () async {
      final clash = recipe(
        'builtin-ca-kho',
        'Ghi đè',
        o: {'source': 'ai_saved'},
      );
      await expectLater(
        repo.save(clash),
        throwsA(isA<RecipeFormatException>()),
      );
      final kept = await repo.getById('builtin-ca-kho');
      expect(kept!.source, RecipeSource.builtin);
      expect(kept.title, isNot('Ghi đè'));
    },
  );

  test(
    'dòng data_json hỏng bị bỏ khỏi danh sách, getById báo lỗi tiếng Việt',
    () async {
      await db.db.update(
        'recipes',
        {'data_json': '{hỏng'},
        where: 'id = ?',
        whereArgs: ['builtin-suon'],
      );
      final all = await repo.query(const RecipeQuery());
      expect(all.length, 2);
      await expectLater(
        repo.getById('builtin-suon'),
        throwsA(isA<RecipeFormatException>()),
      );
    },
  );

  test('search_text lưu bỏ dấu + chữ thường', () async {
    final rows = await db.db.query(
      'recipes',
      columns: ['search_text'],
      where: 'id = ?',
      whereArgs: ['builtin-ca-kho'],
    );
    expect(rows.single['search_text'], 'ca kho to ca loc nuoc mam');
  });
}
