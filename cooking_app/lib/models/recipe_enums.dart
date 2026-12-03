import '../core/utils/meal_time.dart';

enum RecipeCategory { man, canh, xao, sang, trangMieng, khac }

enum RecipeRegion { bac, trung, nam, chung }

enum Difficulty { easy, medium, hard }

enum RecipeSource { builtin, aiSaved, userCustom }

extension RecipeCategoryX on RecipeCategory {
  String get code => this == RecipeCategory.trangMieng ? 'trang_mieng' : name;
  static RecipeCategory? parse(Object? v) =>
      _byCode(RecipeCategory.values, (e) => e.code, v);
}

extension RecipeRegionX on RecipeRegion {
  String get code => name;
  static RecipeRegion? parse(Object? v) =>
      _byCode(RecipeRegion.values, (e) => e.code, v);
}

extension DifficultyX on Difficulty {
  String get code => name;
  static Difficulty? parse(Object? v) =>
      _byCode(Difficulty.values, (e) => e.code, v);
}

extension RecipeSourceX on RecipeSource {
  String get code => switch (this) {
    RecipeSource.builtin => 'builtin',
    RecipeSource.aiSaved => 'ai_saved',
    RecipeSource.userCustom => 'user_custom',
  };
  static RecipeSource? parse(Object? v) =>
      _byCode(RecipeSource.values, (e) => e.code, v);
}

MealType? parseMealType(Object? v) =>
    _byCode(MealType.values, (e) => e.code, v);

T? _byCode<T>(List<T> values, String Function(T) code, Object? v) {
  if (v is! String) return null;
  for (final e in values) {
    if (code(e) == v) return e;
  }
  return null;
}
