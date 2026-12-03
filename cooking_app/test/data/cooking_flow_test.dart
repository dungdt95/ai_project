import 'package:cooking_app/core/database/app_database.dart';
import 'package:cooking_app/data/cooking_flow.dart';
import 'package:cooking_app/data/cooking_session_repository.dart';
import 'package:cooking_app/data/recipe_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase db;
  late FakeClock clock;
  late CookingSessionRepository sessions;
  late RecipeRepository recipes;
  late CookingFlow flow;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    clock = FakeClock(DateTime(2026, 12, 3, 18));
    db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    sessions = CookingSessionRepository(prefs, clock);
    recipes = RecipeRepository(db, clock);
    flow = CookingFlow(sessions, recipes);
  });

  tearDown(() => db.close());

  test('đổi bước thì phiên nấu được lưu với bước mới', () async {
    await flow.saveStep(recipeId: 'builtin-a', stepIndex: 0, servings: 6);
    expect(sessions.load()!.stepIndex, 0);
    await flow.saveStep(recipeId: 'builtin-a', stepIndex: 3, servings: 6);
    final s = sessions.load()!;
    expect(s.recipeId, 'builtin-a');
    expect(s.stepIndex, 3);
    expect(s.servings, 6);
  });

  test('hoàn thành ghi cooking_logs và xoá phiên', () async {
    await flow.saveStep(recipeId: 'builtin-a', stepIndex: 2, servings: 6);
    expect(await recipes.cookedCount('builtin-a'), 0);

    await flow.finish(recipeId: 'builtin-a', servings: 6);

    expect(sessions.load(), isNull);
    expect(await recipes.cookedCount('builtin-a'), 1);
    final rows = await db.db.query('cooking_logs');
    expect(rows.single['recipe_id'], 'builtin-a');
    expect(rows.single['servings'], 6);
    expect(rows.single['cooked_at_ms'], clock.nowMs());
  });

  test('nấu cùng món hai lần ghi hai dòng log', () async {
    await flow.finish(recipeId: 'builtin-a', servings: 4);
    clock.advance(const Duration(days: 1));
    await flow.finish(recipeId: 'builtin-a', servings: 2);
    expect(await recipes.cookedCount('builtin-a'), 2);
    expect(await recipes.cookedCount('builtin-b'), 0);
  });
}
