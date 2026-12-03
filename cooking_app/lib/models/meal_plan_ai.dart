import '../core/utils/meal_time.dart';
import '../core/utils/week_dates.dart';
import 'recipe.dart';
import 'recipe_enums.dart';
import 'recipe_format_exception.dart';

/// Một ô AI đề xuất, chưa kiểm chứng (date/meal còn là chuỗi thô).
class AiPlanSlot {
  const AiPlanSlot({
    required this.date,
    required this.meal,
    required this.recipeId,
    required this.reason,
  });

  final String date;
  final String meal;
  final String recipeId;
  final String reason;
}

/// Một món đã được app chấp nhận trong bản xem trước.
class AiPlanPick {
  const AiPlanPick({
    required this.date,
    required this.meal,
    required this.recipe,
    required this.reason,
  });

  final String date;
  final MealType meal;
  final Recipe recipe;
  final String reason;
}

class MealPlanFilterResult {
  const MealPlanFilterResult({
    required this.picks,
    required this.dropped,
    required this.expectedSlots,
    required this.filledSlots,
  });

  final List<AiPlanPick> picks;

  /// Số đề xuất bị loại (id lạ, ngoài khoảng, bữa lạ, trùng trong ngày…).
  final int dropped;

  /// Số ô (ngày × bữa) người dùng yêu cầu và số ô có ít nhất 1 món hợp lệ.
  final int expectedSlots;
  final int filledSlots;

  /// Dưới 50% số ô hợp lệ thì coi như AI trả kết quả hỏng.
  bool get enoughFilled =>
      expectedSlots > 0 && filledSlots * 2 >= expectedSlots;
}

/// Thư viện tối thiểu để AI xếp lịch có nghĩa.
const int minLibraryForAiPlan = 5;
const int maxDishesPerSlot = 4;

/// Chấp nhận `{"plan": [...]}` hoặc mảng trần; bỏ phần tử sai kiểu.
/// Cấu trúc gốc sai → [RecipeFormatException] (để generateStructured retry).
List<AiPlanSlot> parseAiPlan(Object? json) {
  final list = json is Map ? json['plan'] : json;
  if (list is! List) {
    throw const RecipeFormatException(
      'plan',
      'Kết quả xếp thực đơn không phải là một danh sách.',
    );
  }
  final out = <AiPlanSlot>[];
  for (final e in list) {
    if (e is! Map) continue;
    final date = e['date'];
    final meal = e['meal'];
    final id = e['recipeId'];
    if (date is! String || meal is! String || id is! String) continue;
    final reason = e['reason'];
    out.add(
      AiPlanSlot(
        date: date.trim(),
        meal: meal.trim().toLowerCase(),
        recipeId: id.trim(),
        reason: reason is String ? reason.trim() : '',
      ),
    );
  }
  return out;
}

bool _isMain(Recipe r) =>
    r.category == RecipeCategory.man ||
    r.category == RecipeCategory.canh ||
    r.category == RecipeCategory.xao;

/// Lọc kết quả AI (PLAN_PHASE2 §4.1): bỏ id không có trong [library], ngày ngoài
/// [start, start+days), bữa lạ/không được yêu cầu, món trùng trong cùng ngày, ô
/// trưa/tối không có món mặn/canh/xào (chỉ áp dụng khi thư viện có món như vậy),
/// và giới hạn [maxDishesPerSlot] món mỗi ô.
MealPlanFilterResult filterAiPlan({
  required List<AiPlanSlot> slots,
  required List<Recipe> library,
  required DateTime start,
  required int days,
  required Set<MealType> meals,
}) {
  final byId = {for (final r in library) r.id: r};
  final first = DateTime(start.year, start.month, start.day);
  final validDates = {
    for (var i = 0; i < days; i++) dateKey(addDays(first, i)),
  };
  final libraryHasMain = library.any(_isMain);

  final accepted = <AiPlanPick>[];
  final seenInDay = <String>{}; // 'date|recipeId'
  final perSlot = <String, int>{};
  var dropped = 0;
  for (final s in slots) {
    final meal = parseMealType(s.meal);
    final recipe = byId[s.recipeId];
    if (meal == null ||
        !meals.contains(meal) ||
        recipe == null ||
        !validDates.contains(s.date) ||
        !seenInDay.add('${s.date}|${s.recipeId}')) {
      dropped++;
      continue;
    }
    final slotKey = '${s.date}|${meal.code}';
    final count = perSlot[slotKey] ?? 0;
    if (count >= maxDishesPerSlot) {
      dropped++;
      continue;
    }
    perSlot[slotKey] = count + 1;
    accepted.add(
      AiPlanPick(date: s.date, meal: meal, recipe: recipe, reason: s.reason),
    );
  }

  var picks = accepted;
  if (libraryHasMain) {
    final slotsWithMain = {
      for (final p in accepted)
        if (_isMain(p.recipe)) '${p.date}|${p.meal.code}',
    };
    picks = [
      for (final p in accepted)
        if (p.meal == MealType.breakfast ||
            slotsWithMain.contains('${p.date}|${p.meal.code}'))
          p,
    ];
    dropped += accepted.length - picks.length;
  }
  picks.sort((a, b) {
    final c = a.date.compareTo(b.date);
    return c != 0 ? c : a.meal.index.compareTo(b.meal.index);
  });
  final filled = {for (final p in picks) '${p.date}|${p.meal.code}'}.length;
  return MealPlanFilterResult(
    picks: picks,
    dropped: dropped,
    expectedSlots: days * meals.length,
    filledSlots: filled,
  );
}

/// Giới hạn danh mục gửi AI để prompt không phình khi thư viện lớn.
const int maxCatalogRecipes = 250;

/// Danh mục rút gọn gửi AI: chỉ id, tên, nhóm, thời gian, bữa; KHÔNG gửi nguyên liệu/bước.
List<Map<String, Object?>> buildPlanCatalog(List<Recipe> library) => [
  for (final r in library.take(maxCatalogRecipes))
    {
      'id': r.id,
      'title': r.title,
      'category': r.category.code,
      'totalMinutes': r.totalMinutes,
      'mealTypes': [for (final m in r.mealTypes) m.code],
    },
];
