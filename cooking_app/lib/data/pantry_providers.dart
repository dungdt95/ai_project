import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/grocery_category.dart';
import '../models/pantry_item.dart';
import '../models/pantry_ranking.dart';
import 'pantry_repository.dart';
import 'pantry_service.dart';
import 'providers.dart';
import 'recipe_repository.dart';

final pantryRepositoryProvider = Provider<PantryRepository>(
  (ref) => PantryRepository(ref.watch(appDatabaseProvider)),
);

final pantryServiceProvider = Provider<PantryService>(
  (ref) => PantryService(
    repo: ref.watch(pantryRepositoryProvider),
    notifications: ref.watch(timerNotificationServiceProvider),
    prefs: ref.watch(sharedPreferencesProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// Danh sách đồ trong tủ lạnh; mỗi thao tác ghi xong tự tải lại.
class PantryItems extends AsyncNotifier<List<PantryItem>> {
  PantryService get _service => ref.read(pantryServiceProvider);

  @override
  Future<List<PantryItem>> build() => _service.list();

  Future<void> _reload() async {
    state = AsyncData(await _service.list());
  }

  Future<void> add({
    required String name,
    double? quantity,
    String unit = '',
    GroceryCategory? category,
    int? expiresAtMs,
  }) async {
    await _service.add(
      name: name,
      quantity: quantity,
      unit: unit,
      category: category,
      expiresAtMs: expiresAtMs,
      requestPermission: true,
    );
    await _reload();
  }

  Future<void> edit(PantryItem item) async {
    await _service.update(item);
    await _reload();
  }

  Future<void> remove(String id) async {
    await _service.remove(id);
    await _reload();
  }

  Future<AddNamesResult> addNames(List<String> names) async {
    final result = await _service.addNames(names);
    await _reload();
    return result;
  }

  Future<void> reminderSettingChanged() => _reload();
}

final pantryItemsProvider =
    AsyncNotifierProvider<PantryItems, List<PantryItem>>(PantryItems.new);

/// Công tắc "Nhắc hạn dùng" (mặc định bật).
class PantryRemindersEnabled extends Notifier<bool> {
  @override
  // Đọc thẳng prefs để màn Cài đặt không phụ thuộc dịch vụ thông báo khi chỉ hiển thị.
  bool build() =>
      ref
          .read(sharedPreferencesProvider)
          .getBool(PantryService.remindersPrefsKey) ??
      true;

  Future<void> set(bool value) async {
    state = value;
    await ref.read(pantryServiceProvider).setRemindersEnabled(value);
    await ref.read(pantryItemsProvider.notifier).reminderSettingChanged();
  }
}

final pantryRemindersEnabledProvider =
    NotifierProvider<PantryRemindersEnabled, bool>(PantryRemindersEnabled.new);

/// Món nấu được từ tủ lạnh (rỗng nếu tủ trống).
final pantrySuggestionsProvider =
    FutureProvider.autoDispose<List<PantrySuggestion>>((ref) async {
      final pantry = await ref.watch(pantryItemsProvider.future);
      if (pantry.isEmpty) return const [];
      ref.watch(recipeRevisionProvider);
      final recipes = await ref
          .watch(recipeRepositoryProvider)
          .query(const RecipeQuery());
      return rankRecipesByPantry(
        recipes,
        pantry,
        ref.watch(clockProvider).now(),
      );
    });
