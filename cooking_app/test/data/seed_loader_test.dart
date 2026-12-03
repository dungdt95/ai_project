import 'dart:convert';
import 'dart:io';

import 'package:cooking_app/core/database/app_database.dart';
import 'package:cooking_app/core/utils/meal_time.dart';
import 'package:cooking_app/data/recipe_repository.dart';
import 'package:cooking_app/data/seed_loader.dart';
import 'package:cooking_app/models/recipe.dart';
import 'package:cooking_app/models/recipe_enums.dart';
import 'package:cooking_app/models/recipe_format_exception.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';

String seedText(int version, List<Map<String, Object?>> recipes) =>
    jsonEncode({'seedVersion': version, 'recipes': recipes});

void main() {
  sqfliteFfiInit();

  late AppDatabase db;
  late RecipeRepository repo;
  late SharedPreferences prefs;

  SeedLoader loader(String text) =>
      SeedLoader(repository: repo, prefs: prefs, loadAsset: () async => text);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    repo = RecipeRepository(db, FakeClock(DateTime(2026, 12, 3, 12)));
  });

  tearDown(() => db.close());

  test('lần đầu nạp seed, lần sau cùng phiên bản thì không chạy lại', () async {
    final text = seedText(1, [recipeJson(id: 'builtin-a', title: 'A')]);
    expect(await loader(text).run(), isTrue);
    expect(await repo.count(), 1);
    expect(prefs.getInt('seed_version'), 1);
    expect(await loader(text).run(), isFalse);
  });

  test(
    'tăng seedVersion: cập nhật builtin, giữ yêu thích, xoá món builtin đã bỏ',
    () async {
      await loader(
        seedText(1, [
          recipeJson(id: 'builtin-a', title: 'A'),
          recipeJson(id: 'builtin-b', title: 'B'),
        ]),
      ).run();
      await repo.setFavorite('builtin-a', true);

      final ran = await loader(
        seedText(2, [recipeJson(id: 'builtin-a', title: 'A mới')]),
      ).run();
      expect(ran, isTrue);
      final a = await repo.getById('builtin-a');
      expect(a!.title, 'A mới');
      expect(a.isFavorite, isTrue);
      expect(await repo.getById('builtin-b'), isNull);
      expect(prefs.getInt('seed_version'), 2);
    },
  );

  test('không đụng ai_saved / user_custom khi cập nhật seed', () async {
    await loader(seedText(1, [recipeJson(id: 'builtin-a', title: 'A')])).run();
    await repo.save(
      Recipe.fromJson(
        recipeJson(
          id: 'draft-ai',
          title: 'Món AI',
          overrides: {'source': 'ai_saved'},
        ),
      ),
    );
    await repo.save(
      Recipe.fromJson(
        recipeJson(
          id: 'user-1',
          title: 'Món tôi',
          overrides: {'source': 'user_custom'},
        ),
      ),
    );
    await repo.setFavorite('draft-ai', true);

    // Seed mới không còn builtin-a, và thậm chí cố đè lên id của món người dùng.
    await loader(
      seedText(2, [
        recipeJson(id: 'builtin-b', title: 'B'),
        recipeJson(id: 'user-1', title: 'Bị đè?'),
      ]),
    ).run();

    expect(await repo.getById('builtin-a'), isNull);
    expect((await repo.getById('draft-ai'))!.isFavorite, isTrue);
    expect((await repo.getById('draft-ai'))!.source, RecipeSource.aiSaved);
    final user = await repo.getById('user-1');
    expect(user!.title, 'Món tôi');
    expect(user.source, RecipeSource.userCustom);
  });

  test(
    'seed có món sai: ném lỗi tiếng Việt, DB và seed_version không đổi',
    () async {
      await loader(seedText(1, [recipeJson(id: 'builtin-a', title: 'A')]))
          .run();
      final bad = seedText(2, [
        recipeJson(id: 'builtin-c', title: 'C'),
        recipeJson(id: 'builtin-d', overrides: {'steps': []}),
      ]);
      await expectLater(
        loader(bad).run(),
        throwsA(
          isA<RecipeFormatException>().having(
            (e) => e.path,
            'path',
            'recipes[1].steps',
          ),
        ),
      );
      expect(await repo.count(), 1);
      expect(prefs.getInt('seed_version'), 1);
    },
  );

  test('file seed hỏng / thiếu phiên bản', () async {
    await expectLater(
      loader('không phải json').run(),
      throwsA(isA<RecipeFormatException>()),
    );
    await expectLater(
      loader('[]').run(),
      throwsA(isA<RecipeFormatException>()),
    );
    await expectLater(
      loader('{"recipes": []}').run(),
      throwsA(isA<RecipeFormatException>()),
    );
  });

  group('seed thật assets/data/seed_recipes_vi.json', () {
    late List<Recipe> recipes;

    setUpAll(() {
      final json = jsonDecode(
        File('assets/data/seed_recipes_vi.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      recipes = [for (final r in json['recipes'] as List) Recipe.fromJson(r)];
    });

    test('seedVersion 2: 27 món (19 cũ + 8 món thực hành), id không trùng, qua validator', () {
      expect(recipes.length, 27);
      expect(recipes.map((r) => r.id).toSet().length, recipes.length);
      expect(recipes.every((r) => r.source == RecipeSource.builtin), isTrue);
    });

    test('phân bố đúng DEV_RULES §8.4', () {
      int count(RecipeCategory c) =>
          recipes.where((r) => r.category == c).length;
      expect(count(RecipeCategory.canh), greaterThanOrEqualTo(4));
      expect(count(RecipeCategory.man), greaterThanOrEqualTo(6));
      expect(count(RecipeCategory.xao), greaterThanOrEqualTo(4));
      expect(count(RecipeCategory.sang), greaterThanOrEqualTo(2));
      expect(
        recipes.where((r) => r.totalMinutes <= 20).length,
        greaterThanOrEqualTo(5),
      );
    });

    test('8 món thực hành mới có đủ id theo PLAN_PHASE3 §2.1', () {
      const ids = [
        'com-trang',
        'rau-luoc',
        'trung-luoc',
        'nuoc-mam-cham',
        'thit-luoc',
        'ca-chien',
        'ga-luoc',
        'canh-xuong-bi-do',
      ];
      final have = recipes.map((r) => r.id).toSet();
      for (final id in ids) {
        expect(have, contains('builtin-$id'));
      }
      expect(
        recipes.firstWhere((r) => r.id == 'builtin-nuoc-mam-cham').category,
        RecipeCategory.khac,
      );
    });

    test('an toàn thực phẩm: trứng lòng đào có cảnh báo, gà/thịt heo luộc có bước kiểm tra chín', () {
      String all(String id) {
        final r = recipes.firstWhere((r) => r.id == 'builtin-$id');
        return [
          r.description,
          for (final s in r.steps) ...[s.instruction, ?s.tip],
        ].join('\n');
      }

      expect(all('trung-luoc'), contains('bà bầu'));
      expect(all('trung-luoc'), contains('trẻ nhỏ'));
      expect(all('ga-luoc'), contains('chín kỹ'));
      expect(all('ga-luoc'), contains('nước chảy ra phải trong'));
      expect(all('thit-luoc'), contains('chín kỹ'));
    });

    test('nâng seed 1 → 2 bằng file thật: giữ yêu thích, món ai_saved/user_custom, không sửa món cũ', () async {
      final full = jsonDecode(
        File('assets/data/seed_recipes_vi.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final all = (full['recipes'] as List).cast<Map<String, dynamic>>();
      final old = all.take(19).toList(); // 19 món của seed v1 (thứ tự file)
      expect(old.first['id'], 'builtin-thit-kho-trung');

      await loader(seedText(1, old)).run();
      expect(await repo.count(), 19);
      await repo.setFavorite('builtin-ca-kho-to', true);
      await repo.save(
        Recipe.fromJson(
          recipeJson(
            id: 'ai-1',
            title: 'Món AI',
            overrides: {'source': 'ai_saved'},
          ),
        ),
      );
      await repo.save(
        Recipe.fromJson(
          recipeJson(
            id: 'user-1',
            title: 'Món tôi',
            overrides: {'source': 'user_custom'},
          ),
        ),
      );
      await repo.setFavorite('user-1', true);
      final before = await repo.getById('builtin-thit-kho-trung');

      final ran = await loader(jsonEncode(full)).run();
      expect(ran, isTrue);
      expect(prefs.getInt('seed_version'), 2);
      expect(await repo.count(), 27 + 2); // + ai_saved + user_custom
      expect((await repo.getById('builtin-ca-kho-to'))!.isFavorite, isTrue);
      expect((await repo.getById('ai-1'))!.source, RecipeSource.aiSaved);
      final user = await repo.getById('user-1');
      expect(user!.source, RecipeSource.userCustom);
      expect(user.isFavorite, isTrue);
      expect(await repo.getById('builtin-com-trang'), isNotNull);
      expect(await repo.getById('builtin-canh-xuong-bi-do'), isNotNull);
      // Món cũ không đổi nội dung.
      final after = await repo.getById('builtin-thit-kho-trung');
      expect(jsonEncode(after!.toJson()), jsonEncode(before!.toJson()));
    });

    test(
      'mỗi món có tip và có bữa ăn; nạp được vào DB và tìm kiếm không dấu',
      () async {
        for (final r in recipes) {
          expect(
            r.steps.any((s) => s.tip != null),
            isTrue,
            reason: '${r.title} thiếu tip',
          );
          expect(r.mealTypes, isNotEmpty, reason: r.title);
          expect(
            r.ingredients.any((i) => i.substituteHint != null),
            isTrue,
            reason: '${r.title} thiếu substituteHint',
          );
        }
        final text = File('assets/data/seed_recipes_vi.json')
            .readAsStringSync();
        await loader(text).run();
        expect(await repo.count(), recipes.length);
        expect(
          (await repo.query(const RecipeQuery(text: 'ca kho')))
              .map((r) => r.title),
          contains('Cá kho tộ'),
        );
        expect(
          (await repo.query(const RecipeQuery(text: 'trung'))),
          isNotEmpty,
        );
        expect(
          (await repo.query(const RecipeQuery(mealType: MealType.breakfast)))
              .length,
          greaterThanOrEqualTo(2),
        );
      },
    );
  });
}
