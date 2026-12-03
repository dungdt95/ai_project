import 'recipe_enums.dart';
import 'recipe_validator.dart';
import '../core/utils/meal_time.dart';

class Ingredient {
  const Ingredient({
    required this.name,
    required this.quantity,
    required this.unit,
    this.isOptional = false,
    this.substituteHint,
  });

  final String name;

  /// null = "vừa đủ / tùy khẩu vị", không nhân theo số người.
  final double? quantity;
  final String unit;
  final bool isOptional;
  final String? substituteHint;

  Map<String, Object?> toJson() => {
    'name': name,
    'quantity': quantity,
    'unit': unit,
    'isOptional': isOptional,
    'substituteHint': substituteHint,
  };
}

class RecipeStep {
  const RecipeStep({
    required this.order,
    required this.title,
    required this.instruction,
    this.tip,
    this.durationSeconds = 0,
  });

  final int order;
  final String title;
  final String instruction;
  final String? tip;

  /// 0 = bước không hẹn giờ.
  final int durationSeconds;

  Map<String, Object?> toJson() => {
    'order': order,
    'title': title,
    'instruction': instruction,
    'tip': tip,
    'durationSeconds': durationSeconds,
  };
}

class Recipe {
  const Recipe({
    required this.id,
    this.schemaVersion = 1,
    required this.source,
    required this.title,
    this.description = '',
    required this.category,
    required this.region,
    required this.difficulty,
    required this.mealTypes,
    this.tags = const [],
    required this.prepTimeMinutes,
    required this.cookTimeMinutes,
    required this.baseServings,
    required this.ingredients,
    required this.steps,
    this.createdAtMs = 0,
    this.isFavorite = false,
    this.sourceUrl,
  });

  factory Recipe.fromJson(Object? json, {bool lenient = false}) =>
      RecipeValidator.parse(json, lenient: lenient);

  final String id;
  final int schemaVersion;
  final RecipeSource source;
  final String title;
  final String description;
  final RecipeCategory category;
  final RecipeRegion region;
  final Difficulty difficulty;
  final List<MealType> mealTypes;
  final List<String> tags;
  final int prepTimeMinutes;
  final int cookTimeMinutes;
  final int baseServings;
  final List<Ingredient> ingredients;
  final List<RecipeStep> steps;
  final int createdAtMs;

  /// Không nằm trong JSON: lưu ở cột riêng để cập nhật seed không mất yêu thích.
  final bool isFavorite;

  /// Trường tuỳ chọn (món import từ link): schemaVersion vẫn là 1, bản cũ bỏ qua được.
  final String? sourceUrl;

  int get totalMinutes => prepTimeMinutes + cookTimeMinutes;

  Recipe copyWith({
    bool? isFavorite,
    RecipeSource? source,
    String? id,
    String? sourceUrl,
  }) => Recipe(
    id: id ?? this.id,
    schemaVersion: schemaVersion,
    source: source ?? this.source,
    title: title,
    description: description,
    category: category,
    region: region,
    difficulty: difficulty,
    mealTypes: mealTypes,
    tags: tags,
    prepTimeMinutes: prepTimeMinutes,
    cookTimeMinutes: cookTimeMinutes,
    baseServings: baseServings,
    ingredients: ingredients,
    steps: steps,
    createdAtMs: createdAtMs,
    isFavorite: isFavorite ?? this.isFavorite,
    sourceUrl: sourceUrl ?? this.sourceUrl,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'schemaVersion': schemaVersion,
    'source': source.code,
    'title': title,
    'description': description,
    'category': category.code,
    'region': region.code,
    'difficulty': difficulty.code,
    'mealTypes': [for (final m in mealTypes) m.code],
    'tags': tags,
    'prepTimeMinutes': prepTimeMinutes,
    'cookTimeMinutes': cookTimeMinutes,
    'baseServings': baseServings,
    'ingredients': [for (final i in ingredients) i.toJson()],
    'steps': [for (final s in steps) s.toJson()],
    'createdAtMs': createdAtMs,
    if (sourceUrl != null) 'sourceUrl': sourceUrl,
  };
}
