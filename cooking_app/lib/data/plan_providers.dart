import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../core/utils/grocery_category.dart';
import '../core/utils/meal_time.dart';
import '../core/utils/week_dates.dart';
import '../models/meal_plan_ai.dart';
import '../models/meal_plan_entry.dart';
import '../models/recipe.dart';
import '../models/shopping_item.dart';
import 'meal_plan_repository.dart';
import 'pantry_providers.dart';
import 'pantry_service.dart';
import 'providers.dart';
import 'recipe_repository.dart';
import 'share_service.dart';
import 'shopping_repository.dart';
import 'shopping_service.dart';

final mealPlanRepositoryProvider = Provider<MealPlanRepository>(
  (ref) => MealPlanRepository(ref.watch(appDatabaseProvider)),
);

final shoppingRepositoryProvider = Provider<ShoppingRepository>(
  (ref) => ShoppingRepository(ref.watch(appDatabaseProvider)),
);

final shoppingServiceProvider = Provider<ShoppingService>(
  (ref) => ShoppingService(
    shopping: ref.watch(shoppingRepositoryProvider),
    plan: ref.watch(mealPlanRepositoryProvider),
    recipes: ref.watch(recipeRepositoryProvider),
    pantry: ref.watch(pantryRepositoryProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// Được override trong main() (bản thật) hoặc trong test (bản giả).
final shareServiceProvider = Provider<ShareService>(
  (ref) => throw UnimplementedError('shareServiceProvider chưa được override'),
);

/// Tăng mỗi khi thực đơn đổi để màn tuần tải lại.
class PlanRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final planRevisionProvider = NotifierProvider<PlanRevision, int>(
  PlanRevision.new,
);

/// Thứ 2 của tuần đang xem (giờ địa phương, theo Clock).
class WeekStart extends Notifier<DateTime> {
  @override
  DateTime build() => mondayOf(ref.read(clockProvider).now());

  void shift(int weeks) => state = addDays(state, 7 * weeks);

  void today() => state = mondayOf(ref.read(clockProvider).now());
}

final weekStartProvider = NotifierProvider<WeekStart, DateTime>(WeekStart.new);

final weekEntriesProvider = FutureProvider.autoDispose<List<MealPlanEntry>>((
  ref,
) {
  final monday = ref.watch(weekStartProvider);
  ref.watch(planRevisionProvider);
  return ref
      .watch(mealPlanRepositoryProvider)
      .listRange(dateKey(monday), dateKey(addDays(monday, 6)));
});

/// Toàn bộ thư viện theo id (để tra tên món trong thực đơn; thiếu id = món đã bị xoá).
final libraryByIdProvider = FutureProvider.autoDispose<Map<String, Recipe>>((
  ref,
) async {
  ref.watch(recipeRevisionProvider);
  final all = await ref
      .watch(recipeRepositoryProvider)
      .query(const RecipeQuery());
  return {for (final r in all) r.id: r};
});

/// Thêm một món vào thực đơn; số người mặc định lấy từ hồ sơ gia đình.
Future<void> addToPlan(
  WidgetRef ref, {
  required DateTime date,
  required MealType meal,
  required String recipeId,
  int? servings,
}) async {
  final entry = MealPlanEntry(
    id: const Uuid().v4(),
    date: dateKey(date),
    meal: meal,
    recipeId: recipeId,
    servings: (servings ?? ref.read(familyProfileProvider).defaultServings)
        .clamp(1, 20),
    createdAtMs: ref.read(clockProvider).nowMs(),
  );
  await ref.read(mealPlanRepositoryProvider).insert(entry);
  ref.read(planRevisionProvider.notifier).bump();
}

enum ApplyMode { fillEmpty, overwrite }

/// Áp dụng bản xem trước AI. [fillEmpty]: chỉ thêm vào các ô (ngày+bữa) đang trống.
/// [overwrite]: xoá các ô thuộc khoảng/bữa đã chọn rồi thêm. Trả số món đã thêm.
Future<int> applyAiPlan(
  WidgetRef ref, {
  required MealPlanFilterResult result,
  required DateTime start,
  required int days,
  required Set<MealType> meals,
  required ApplyMode mode,
}) async {
  final added = await ref
      .read(mealPlanRepositoryProvider)
      .applyPicks(
        picks: result.picks,
        from: dateKey(start),
        to: dateKey(addDays(start, days - 1)),
        meals: meals,
        overwrite: mode == ApplyMode.overwrite,
        servings: ref.read(familyProfileProvider).defaultServings,
        nowMs: ref.read(clockProvider).nowMs(),
      );
  ref.read(planRevisionProvider.notifier).bump();
  return added;
}

/// Danh sách đi chợ; mỗi thao tác ghi xong tự tải lại.
class ShoppingItems extends AsyncNotifier<List<ShoppingItem>> {
  ShoppingService get _service => ref.read(shoppingServiceProvider);

  @override
  Future<List<ShoppingItem>> build() => _service.list();

  Future<void> _reload() async {
    state = AsyncData(await _service.list());
  }

  Future<int> generate(DateTime from, DateTime to) async {
    final n = await _service.generate(from, to);
    await _reload();
    return n;
  }

  Future<void> addManual(
    String name, {
    double? quantity,
    String unit = '',
    GroceryCategory? category,
  }) async {
    await _service.addManual(
      name: name,
      quantity: quantity,
      unit: unit,
      category: category,
    );
    await _reload();
  }

  Future<void> setChecked(String id, bool checked) async {
    await _service.setChecked(id, checked);
    await _reload();
  }

  Future<void> remove(String id) async {
    await _service.remove(id);
    await _reload();
  }

  Future<void> clearChecked() async {
    await _service.clearChecked();
    await _reload();
  }

  Future<void> clearAll() async {
    await _service.clearAll();
    await _reload();
  }

  /// "Đã mua xong"; trả số món mới thêm vào tủ (null nếu không tick gì hoặc không thêm).
  Future<AddNamesResult?> finish({required bool addToPantry}) async {
    final result = await _service.finishShopping(
      ref.read(pantryServiceProvider),
      addToPantry: addToPantry,
    );
    await _reload();
    if (addToPantry) ref.invalidate(pantryItemsProvider);
    return result;
  }
}

final shoppingItemsProvider =
    AsyncNotifierProvider<ShoppingItems, List<ShoppingItem>>(ShoppingItems.new);
