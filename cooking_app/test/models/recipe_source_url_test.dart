import 'dart:convert';

import 'package:cooking_app/core/database/app_database.dart';
import 'package:cooking_app/data/recipe_repository.dart';
import 'package:cooking_app/models/recipe.dart';
import 'package:cooking_app/models/recipe_enums.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';

void main() {
  sqfliteFfiInit();

  group('Recipe.sourceUrl (trường tuỳ chọn, schemaVersion vẫn 1)', () {
    test('round-trip có sourceUrl', () {
      final r = testRecipe(
        id: 'user-1',
        overrides: {
          'source': 'user_custom',
          'sourceUrl': 'https://monngon.vn/ga-kho?x=1',
        },
      );
      expect(r.sourceUrl, 'https://monngon.vn/ga-kho?x=1');
      final json = r.toJson();
      expect(json['sourceUrl'], 'https://monngon.vn/ga-kho?x=1');
      expect(json['schemaVersion'], 1);
      final again = Recipe.fromJson(jsonDecode(jsonEncode(json)));
      expect(again.sourceUrl, r.sourceUrl);
      expect(again.toJson(), json);
    });

    test(
      'tương thích ngược: JSON cũ không có sourceUrl, toJson không thêm khoá',
      () {
        final r = Recipe.fromJson(recipeJson());
        expect(r.sourceUrl, isNull);
        expect(r.toJson().containsKey('sourceUrl'), isFalse);
      },
    );

    test('giá trị không phải http(s) bị bỏ qua, không làm hỏng món', () {
      for (final bad in [
        'javascript:alert(1)',
        'ftp://a.com/x',
        'khong-phai-link',
        '',
        42,
        'https://${'a' * 2100}.com',
      ]) {
        final r = Recipe.fromJson(recipeJson(overrides: {'sourceUrl': bad}));
        expect(r.sourceUrl, isNull, reason: '$bad');
      }
    });

    test('copyWith giữ sourceUrl', () {
      final r = testRecipe(overrides: {'sourceUrl': 'https://a.vn/b'});
      expect(r.copyWith(isFavorite: true).sourceUrl, 'https://a.vn/b');
    });
  });

  group('lưu bản nháp import', () {
    late AppDatabase db;
    late RecipeRepository repo;

    setUp(() async {
      db = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      repo = RecipeRepository(db, FakeClock(DateTime(2026, 12, 3)));
    });

    tearDown(() => db.close());

    test(
      'user_custom → id user-…, giữ nguồn và sourceUrl sau khi đọc lại',
      () async {
        final draft = testRecipe(
          id: 'draft-1',
          overrides: {
            'source': 'user_custom',
            'sourceUrl': 'https://www.youtube.com/watch?v=abcdef123',
          },
        );
        final saved = await repo.saveDraft(draft);
        expect(saved.id, startsWith('user-'));
        expect(saved.source, RecipeSource.userCustom);
        final loaded = await repo.getById(saved.id);
        expect(loaded!.source, RecipeSource.userCustom);
        expect(loaded.sourceUrl, 'https://www.youtube.com/watch?v=abcdef123');
        // Có trong bộ lọc nguồn "Tự thêm".
        final custom = await repo.query(
          const RecipeQuery(source: RecipeSource.userCustom),
        );
        expect(custom.map((r) => r.id), [saved.id]);
      },
    );

    test('bản nháp AI thường vẫn thành ai_saved, id ai-…', () async {
      final saved = await repo.saveDraft(testRecipe(id: 'draft-2'));
      expect(saved.id, startsWith('ai-'));
      expect(saved.source, RecipeSource.aiSaved);
    });
  });
}
