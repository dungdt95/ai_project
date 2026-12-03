import 'recipe_enums.dart';
import 'recipe_format_exception.dart';

/// Tuỳ chọn nhanh khi gợi ý món / sinh công thức.
enum QuickOption {
  under20('Dưới 20 phút', 'tổng thời gian nấu không quá 20 phút'),
  forKids('Cho bé', 'phù hợp cho trẻ nhỏ: nêm nhạt, mềm, dễ ăn, không cay'),
  lowOil('Ít dầu mỡ', 'ít dầu mỡ, ưu tiên luộc/hấp/nấu canh');

  const QuickOption(this.label, this.promptHint);
  final String label;
  final String promptHint;
}

/// Một món AI gợi ý từ nguyên liệu.
class DishSuggestion {
  const DishSuggestion({
    required this.name,
    required this.reason,
    required this.totalMinutes,
    required this.difficulty,
  });

  final String name;
  final String reason;
  final int totalMinutes;
  final Difficulty difficulty;
}

/// Kết quả tác vụ 1: nguyên liệu nhận diện + 3–5 món gợi ý (PLAN §4.3).
class ScanResult {
  const ScanResult({required this.ingredients, required this.suggestions});

  static const int maxSuggestions = 5;

  final List<String> ingredients;
  final List<DishSuggestion> suggestions;

  /// Lenient: bỏ phần tử rỗng/sai kiểu, enum lạ → mặc định. Cấu trúc sai → [RecipeFormatException].
  factory ScanResult.fromJson(Object? json) {
    if (json is! Map) {
      throw const RecipeFormatException(
        'scan',
        'Kết quả nhận diện không phải là một đối tượng.',
      );
    }
    final rawIngredients = json['ingredients'];
    if (rawIngredients is! List) {
      throw const RecipeFormatException(
        'ingredients',
        'Thiếu danh sách nguyên liệu nhận diện.',
      );
    }
    final seen = <String>{};
    final ingredients = [
      for (final e in rawIngredients)
        if (e is String &&
            e.trim().isNotEmpty &&
            seen.add(e.trim().toLowerCase()))
          e.trim(),
    ];

    final rawSuggestions = json['suggestions'];
    if (rawSuggestions is! List) {
      throw const RecipeFormatException(
        'suggestions',
        'Thiếu danh sách món gợi ý.',
      );
    }
    final suggestions = <DishSuggestion>[];
    for (final e in rawSuggestions) {
      if (e is! Map) continue;
      final name = e['name'];
      if (name is! String || name.trim().isEmpty) continue;
      final minutes = e['totalMinutes'];
      final reason = e['reason'];
      suggestions.add(
        DishSuggestion(
          name: name.trim(),
          reason: reason is String ? reason.trim() : '',
          totalMinutes: minutes is num && minutes.isFinite
              ? minutes.round().clamp(0, 600)
              : 0,
          difficulty: DifficultyX.parse(e['difficulty']) ?? Difficulty.medium,
        ),
      );
      if (suggestions.length >= maxSuggestions) break;
    }
    return ScanResult(ingredients: ingredients, suggestions: suggestions);
  }
}
