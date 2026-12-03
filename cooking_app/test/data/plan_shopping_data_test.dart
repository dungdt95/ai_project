import 'package:cooking_app/core/database/app_database.dart';
import 'package:cooking_app/core/utils/meal_time.dart';
import 'package:cooking_app/data/meal_plan_repository.dart';
import 'package:cooking_app/data/pantry_repository.dart';
import 'package:cooking_app/data/pantry_service.dart';
import 'package:cooking_app/data/recipe_repository.dart';
import 'package:cooking_app/data/shopping_repository.dart';
import 'package:cooking_app/data/shopping_service.dart';
import 'package:cooking_app/models/meal_plan_ai.dart';
import 'package:cooking_app/models/meal_plan_entry.dart';
import 'package:cooking_app/models/shopping_item.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';

Map<String, Object?> _ing(String name, double? q, String unit) => {
  'name': name,
  'quantity': q,
  'unit': unit,
  'isOptional': false,
  'substituteHint': null,
};

void main() {
  sqfliteFfiInit();
  late AppDatabase db;
  late FakeClock clock;
  late MealPlanRepository plan;
  late ShoppingRepository shopping;
  late PantryRepository pantryRepo;
  late RecipeRepository recipes;
  late ShoppingService service;
  late PantryService pantryService;

  MealPlanEntry entry(
    String id,
    String date,
    String recipeId, {
    MealType meal = MealType.dinner,
    int servings = 4,
  }) => MealPlanEntry(
    id: id,
    date: date,
    meal: meal,
    recipeId: recipeId,
    servings: servings,
    createdAtMs: 1,
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    clock = FakeClock(DateTime(2026, 12, 3, 9));
    plan = MealPlanRepository(db);
    shopping = ShoppingRepository(db);
    pantryRepo = PantryRepository(db);
    recipes = RecipeRepository(db, clock);
    service = ShoppingService(
      shopping: shopping,
      plan: plan,
      recipes: recipes,
      pantry: pantryRepo,
      clock: clock,
    );
    pantryService = PantryService(
      repo: pantryRepo,
      notifications: FakeNotifications(),
      prefs: prefs,
      clock: clock,
    );
    await recipes.save(
      testRecipe(
        id: 'user-1',
        title: 'Gà xào',
        overrides: {
          'source': 'user_custom',
          'ingredients': [_ing('Thịt gà', 500, 'g'), _ing('Cà chua', 2, 'quả')],
        },
      ),
    );
  });

  tearDown(() => db.close());

  group('MealPlanRepository', () {
    test('listRange chỉ lấy ngày trong khoảng, sắp theo ngày', () async {
      await plan.insert(entry('a', '2026-12-04', 'user-1'));
      await plan.insert(entry('b', '2026-11-30', 'user-1'));
      await plan.insert(entry('c', '2026-12-07', 'user-1'));
      final week = await plan.listRange('2026-11-30', '2026-12-06');
      expect(week.map((e) => e.id), ['b', 'a']);
    });

    test('đổi số người, xoá', () async {
      await plan.insert(entry('a', '2026-12-04', 'user-1'));
      await plan.updateServings('a', 6);
      expect(
        (await plan.listRange('2026-12-04', '2026-12-04')).single.servings,
        6,
      );
      await plan.delete('a');
      expect(await plan.listRange('2026-12-01', '2026-12-31'), isEmpty);
    });

    test('dòng DB hỏng bị bỏ qua, không làm lỗi cả tuần', () async {
      await plan.insert(entry('ok', '2026-12-04', 'user-1'));
      await db.db.insert('meal_plan_entries', {
        'id': 'bad',
        'date': '2026-12-04',
        'meal': 'brunch',
        'recipe_id': 'x',
        'servings': 2,
        'created_at_ms': 1,
      });
      final list = await plan.listRange('2026-12-01', '2026-12-31');
      expect(list.map((e) => e.id), ['ok']);
    });

    test(
      'món đã bị xoá khỏi thư viện vẫn nằm trong thực đơn (không lỗi)',
      () async {
        await plan.insert(entry('a', '2026-12-04', 'khong-con-nua'));
        final list = await plan.listRange('2026-12-04', '2026-12-04');
        expect(list.single.recipeId, 'khong-con-nua');
        expect(await recipes.getById('khong-con-nua'), isNull);
      },
    );

    group('applyPicks', () {
      final r = testRecipe(id: 'user-1');
      AiPlanPick pick(String date, MealType meal) =>
          AiPlanPick(date: date, meal: meal, recipe: r, reason: '');

      test('thay các ô trống: giữ ô đã có, chỉ thêm ô trống', () async {
        await plan.insert(
          entry('keep', '2026-12-03', 'user-1', meal: MealType.lunch),
        );
        final n = await plan.applyPicks(
          picks: [
            pick('2026-12-03', MealType.lunch),
            pick('2026-12-03', MealType.dinner),
            pick('2026-12-04', MealType.lunch),
          ],
          from: '2026-12-03',
          to: '2026-12-04',
          meals: {MealType.lunch, MealType.dinner},
          overwrite: false,
          servings: 3,
          nowMs: 5,
        );
        expect(n, 2);
        final all = await plan.listRange('2026-12-03', '2026-12-04');
        expect(all.length, 3);
        expect(all.where((e) => e.id == 'keep').single.servings, 4);
        expect(
          all.where((e) => e.id != 'keep').every((e) => e.servings == 3),
          isTrue,
        );
      });

      test(
        'ghi đè: xoá đúng ô thuộc khoảng + bữa đã chọn, giữ bữa/ngày khác',
        () async {
          await plan.insert(
            entry('l', '2026-12-03', 'user-1', meal: MealType.lunch),
          );
          await plan.insert(
            entry('b', '2026-12-03', 'user-1', meal: MealType.breakfast),
          );
          await plan.insert(
            entry('out', '2026-12-10', 'user-1', meal: MealType.lunch),
          );
          final n = await plan.applyPicks(
            picks: [pick('2026-12-03', MealType.lunch)],
            from: '2026-12-03',
            to: '2026-12-04',
            meals: {MealType.lunch, MealType.dinner},
            overwrite: true,
            servings: 2,
            nowMs: 5,
          );
          expect(n, 1);
          final all = await plan.listRange('2026-12-01', '2026-12-31');
          expect(all.map((e) => e.id), isNot(contains('l')));
          expect(all.map((e) => e.id), containsAll(['b', 'out']));
          expect(all.length, 3);
        },
      );
    });
  });

  group('ShoppingService', () {
    test('generate: gộp từ thực đơn trong khoảng, bỏ món đã xoá', () async {
      await plan.insert(entry('a', '2026-12-04', 'user-1', servings: 8));
      await plan.insert(entry('b', '2026-12-05', 'da-xoa'));
      await plan.insert(entry('c', '2026-12-20', 'user-1')); // ngoài khoảng
      final n = await service.generate(
        DateTime(2026, 11, 30),
        DateTime(2026, 12, 6),
      );
      expect(n, 2);
      final list = await service.list();
      final ga = list.firstWhere((i) => i.name == 'Thịt gà');
      expect(ga.quantity, 1);
      expect(ga.unit, 'kg');
      expect(ga.source, ShoppingSource.plan);
      expect(ga.nameKey, 'thit ga');
    });

    test(
      'tạo lại giữ dòng manual và dòng đã tick, thay dòng plan chưa tick',
      () async {
        await plan.insert(entry('a', '2026-12-04', 'user-1'));
        await service.generate(DateTime(2026, 11, 30), DateTime(2026, 12, 6));
        await service.addManual(name: 'Bột giặt');
        var list = await service.list();
        final ga = list.firstWhere((i) => i.name == 'Thịt gà');
        final tomato = list.firstWhere((i) => i.name == 'Cà chua');
        await service.setChecked(ga.id, true); // đã mua thịt gà
        final tomatoOldId = tomato.id;

        // Thực đơn đổi: thêm một món nữa rồi tạo lại.
        await plan.insert(entry('b', '2026-12-05', 'user-1'));
        await service.generate(DateTime(2026, 11, 30), DateTime(2026, 12, 6));
        list = await service.list();

        expect(list.where((i) => i.name == 'Bột giặt').length, 1);
        final gaRows = list.where((i) => i.name == 'Thịt gà').toList();
        // Dòng đã tick (500 g) giữ nguyên; nhu cầu mới 1 kg khác lượng nên hiện thêm.
        expect(gaRows.length, 2);
        final bought = gaRows.firstWhere((i) => i.checked);
        expect(bought.id, ga.id);
        expect(bought.quantity, 500);
        final fresh = gaRows.firstWhere((i) => !i.checked);
        expect(fresh.quantity, 1);
        expect(fresh.unit, 'kg');
        final tomatoRows = list.where((i) => i.name == 'Cà chua').toList();
        expect(tomatoRows.length, 1);
        expect(tomatoRows.single.id, isNot(tomatoOldId));
        expect(tomatoRows.single.quantity, 4);
        expect(tomatoRows.single.checked, isFalse);
      },
    );

    test(
      'tạo lại khi thực đơn không đổi không nhân đôi dòng đã tick',
      () async {
        await plan.insert(entry('a', '2026-12-04', 'user-1'));
        await service.generate(DateTime(2026, 11, 30), DateTime(2026, 12, 6));
        final ga = (await service.list()).firstWhere(
          (i) => i.name == 'Thịt gà',
        );
        await service.setChecked(ga.id, true);
        await service.generate(DateTime(2026, 11, 30), DateTime(2026, 12, 6));
        final rows = (await service.list()).where((i) => i.name == 'Thịt gà');
        expect(rows.length, 1);
        expect(rows.single.checked, isTrue);
      },
    );

    test(
      'tạo lại khi thực đơn trống xoá dòng plan chưa tick nhưng giữ manual',
      () async {
        await plan.insert(entry('a', '2026-12-04', 'user-1'));
        await service.generate(DateTime(2026, 11, 30), DateTime(2026, 12, 6));
        await service.addManual(name: 'Giấy ăn', quantity: 2, unit: 'gói');
        await plan.delete('a');
        final n = await service.generate(
          DateTime(2026, 11, 30),
          DateTime(2026, 12, 6),
        );
        expect(n, 0);
        final list = await service.list();
        expect(list.map((i) => i.name), ['Giấy ăn']);
        expect(list.single.source, ShoppingSource.manual);
        expect(list.single.unit, 'gói');
      },
    );

    test('addManual: tên rỗng → null; nhóm tự đoán', () async {
      expect(await service.addManual(name: '   '), isNull);
      final item = await service.addManual(name: 'Cá lóc');
      expect(item!.category.code, 'thit_ca');
      expect(await service.list(), hasLength(1));
    });

    test('tick, xoá dòng đã tick, xoá hết', () async {
      final a = (await service.addManual(name: 'Hành'))!;
      await service.addManual(name: 'Tỏi');
      await service.setChecked(a.id, true);
      await service.clearChecked();
      expect((await service.list()).map((i) => i.name), ['Tỏi']);
      await service.clearAll();
      expect(await service.list(), isEmpty);
    });

    test('Đã mua xong: thêm dòng đã tick vào tủ lạnh (bỏ trùng) rồi xoá khỏi danh sách', () async {
      await pantryService.add(name: 'Hành lá');
      final a = (await service.addManual(name: 'Trứng gà'))!;
      final b = (await service.addManual(name: 'Hành lá'))!;
      await service.addManual(name: 'Chưa mua');
      await service.setChecked(a.id, true);
      await service.setChecked(b.id, true);

      final r = await service.finishShopping(pantryService, addToPantry: true);
      expect(r!.added, 1);
      expect(r.skipped, 1);
      expect((await service.list()).map((i) => i.name), ['Chưa mua']);
      final names = (await pantryRepo.list()).map((i) => i.name).toSet();
      expect(names, {'Hành lá', 'Trứng gà'});
      // Trứng thuộc nhóm thịt/cá/trứng nên có hạn mặc định 2 ngày.
      final egg = (await pantryRepo.list()).firstWhere(
        (i) => i.name == 'Trứng gà',
      );
      expect(egg.expiresAtMs, isNotNull);
    });

    test('Đã mua xong không thêm vào tủ khi chọn "Không thêm"; không tick gì → null', () async {
      expect(
        await service.finishShopping(pantryService, addToPantry: true),
        isNull,
      );
      final a = (await service.addManual(name: 'Sữa'))!;
      await service.setChecked(a.id, true);
      final r = await service.finishShopping(pantryService, addToPantry: false);
      expect(r, isNull);
      expect(await service.list(), isEmpty);
      expect(await pantryRepo.list(), isEmpty);
    });
  });
}
