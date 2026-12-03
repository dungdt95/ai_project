import 'package:cooking_app/core/database/app_database.dart';
import 'package:cooking_app/data/recipe_repository.dart';
import 'package:cooking_app/models/recipe_enums.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';

void main() {
  sqfliteFfiInit();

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
    'saveDraft: id ai-<uuid>, source ai_saved, tìm được qua lọc nguồn',
    () async {
      final draft = testRecipe(
        id: 'draft-123',
        title: 'Cá chiên sả',
        overrides: {'source': 'ai_saved'},
      );
      final saved = await repo.saveDraft(draft);
      expect(saved.id, startsWith('ai-'));
      expect(saved.id, isNot(contains('draft')));
      expect(saved.source, RecipeSource.aiSaved);

      final found = await repo.query(
        const RecipeQuery(source: RecipeSource.aiSaved),
      );
      expect(found.map((r) => r.id), [saved.id]);
      expect((await repo.getById(saved.id))!.title, 'Cá chiên sả');
      expect(await repo.getById('draft-123'), isNull);
      expect(
        await repo.query(const RecipeQuery(source: RecipeSource.builtin)),
        isEmpty,
      );
    },
  );

  test(
    'lưu hai lần tạo hai món khác nhau; seed sync không xoá ai_saved',
    () async {
      final a = await repo.saveDraft(testRecipe(id: 'draft-1'));
      final b = await repo.saveDraft(testRecipe(id: 'draft-1'));
      expect(a.id, isNot(b.id));
      await repo.syncBuiltin([testRecipe(id: 'builtin-x')]);
      final ai = await repo.query(
        const RecipeQuery(source: RecipeSource.aiSaved),
      );
      expect(ai, hasLength(2));
    },
  );
}
