import '../core/utils/meal_time.dart';
import '../core/utils/week_dates.dart';
import 'recipe_enums.dart';

/// Một món trong thực đơn (bảng `meal_plan_entries`).
class MealPlanEntry {
  const MealPlanEntry({
    required this.id,
    required this.date,
    required this.meal,
    required this.recipeId,
    required this.servings,
    required this.createdAtMs,
  });

  final String id;

  /// 'YYYY-MM-DD' giờ địa phương.
  final String date;
  final MealType meal;
  final String recipeId;
  final int servings;
  final int createdAtMs;

  MealPlanEntry copyWith({int? servings}) => MealPlanEntry(
    id: id,
    date: date,
    meal: meal,
    recipeId: recipeId,
    servings: servings ?? this.servings,
    createdAtMs: createdAtMs,
  );

  Map<String, Object?> toRow() => {
    'id': id,
    'date': date,
    'meal': meal.code,
    'recipe_id': recipeId,
    'servings': servings,
    'created_at_ms': createdAtMs,
  };

  /// Dòng sai kiểu / ngày hay bữa lạ → null (bỏ qua dòng, không làm lỗi cả tuần).
  static MealPlanEntry? fromRow(Map<String, Object?> row) {
    final id = row['id'];
    final date = row['date'];
    final meal = parseMealType(row['meal']);
    final recipeId = row['recipe_id'];
    final servings = row['servings'];
    final created = row['created_at_ms'];
    if (id is! String ||
        date is! String ||
        parseDateKey(date) == null ||
        meal == null ||
        recipeId is! String ||
        servings is! int ||
        created is! int) {
      return null;
    }
    return MealPlanEntry(
      id: id,
      date: date,
      meal: meal,
      recipeId: recipeId,
      servings: servings.clamp(1, 20),
      createdAtMs: created,
    );
  }
}
