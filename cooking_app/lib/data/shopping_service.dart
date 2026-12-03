import 'package:uuid/uuid.dart';

import '../core/utils/clock.dart';
import '../core/utils/grocery_category.dart';
import '../core/utils/vn_text.dart';
import '../core/utils/week_dates.dart';
import '../models/shopping_item.dart';
import '../models/shopping_list_builder.dart';
import 'meal_plan_repository.dart';
import 'pantry_repository.dart';
import 'pantry_service.dart';
import 'recipe_repository.dart';
import 'shopping_repository.dart';

/// Nghiệp vụ đi chợ (PLAN_PHASE2 §4.2): tạo từ thực đơn, thêm tay, "Đã mua xong".
class ShoppingService {
  ShoppingService({
    required this._shopping,
    required this._plan,
    required this._recipes,
    required this._pantry,
    required this._clock,
  });

  final ShoppingRepository _shopping;
  final MealPlanRepository _plan;
  final RecipeRepository _recipes;
  final PantryRepository _pantry;
  final Clock _clock;

  Future<List<ShoppingItem>> list() => _shopping.list();

  /// Tạo lại phần `plan` từ thực đơn các ngày [from]..[to] (gồm cả hai đầu).
  /// Giữ dòng manual và dòng đã tick; một dòng mới GIỐNG HỆT (tên, đơn vị, lượng)
  /// dòng `plan` đã tick thì bỏ vì đã mua rồi; khác lượng thì vẫn hiện để mua thêm.
  /// Trả số dòng mới.
  Future<int> generate(DateTime from, DateTime to) async {
    final entries = await _plan.listRange(dateKey(from), dateKey(to));
    final recipes = await _recipes.query(const RecipeQuery());
    final pantry = await _pantry.list();
    final lines = buildShoppingList(
      entries,
      recipes,
      pantry,
      now: _clock.now(),
    );
    final existing = await _shopping.list();
    final boughtKeys = {
      for (final i in existing)
        if (i.checked && i.source == ShoppingSource.plan)
          '${shoppingNameKey(i.name)}|${i.unit.trim().toLowerCase()}|${i.quantity}',
    };
    final now = _clock.nowMs();
    final fresh = [
      for (final l in lines)
        if (!boughtKeys.contains(
          '${shoppingNameKey(l.name)}|${l.unit.trim().toLowerCase()}|${l.quantity}',
        ))
          ShoppingItem(
            id: const Uuid().v4(),
            name: l.name,
            nameKey: normalizeSearch(l.name),
            quantity: l.quantity,
            unit: l.unit,
            category: l.category,
            source: ShoppingSource.plan,
            createdAtMs: now,
          ),
    ];
    await _shopping.replacePlanItems(fresh);
    return fresh.length;
  }

  /// Trả null nếu tên rỗng.
  Future<ShoppingItem?> addManual({
    required String name,
    double? quantity,
    String unit = '',
    GroceryCategory? category,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
    final item = ShoppingItem(
      id: const Uuid().v4(),
      name: trimmed,
      nameKey: normalizeSearch(trimmed),
      quantity: quantity,
      unit: unit.trim(),
      category: category ?? categorizeIngredient(trimmed),
      source: ShoppingSource.manual,
      createdAtMs: _clock.nowMs(),
    );
    await _shopping.insert(item);
    return item;
  }

  Future<void> setChecked(String id, bool checked) =>
      _shopping.setChecked(id, checked);

  Future<void> remove(String id) => _shopping.delete(id);

  Future<void> clearAll() => _shopping.deleteAll();

  Future<void> clearChecked() => _shopping.deleteChecked();

  /// "Đã mua xong": thêm các dòng đã tick vào tủ lạnh (nếu [addToPantry]; nhóm +
  /// hạn mặc định do [PantryService.addNames]) rồi xoá khỏi danh sách.
  Future<AddNamesResult?> finishShopping(
    PantryService pantry, {
    required bool addToPantry,
  }) async {
    final checked = [
      for (final i in await _shopping.list())
        if (i.checked) i,
    ];
    if (checked.isEmpty) return null;
    AddNamesResult? result;
    if (addToPantry) {
      result = await pantry.addNames([for (final i in checked) i.name]);
    }
    await _shopping.deleteChecked();
    return result;
  }
}
