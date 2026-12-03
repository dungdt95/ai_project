import '../core/utils/vn_text.dart';
import 'family_profile.dart';
import 'recipe.dart';

/// Nguyên liệu của [recipe] trùng với dị ứng / món không ăn trong hồ sơ.
/// So khớp bỏ dấu, chữ thường, theo kiểu "chứa chuỗi" (PLAN §4.3).
/// Trả về danh sách tên nguyên liệu vi phạm (không trùng lặp, giữ thứ tự).
List<String> findAllergenConflicts(Recipe recipe, FamilyProfile profile) {
  final banned = <String>[
    for (final s in profile.forbiddenIngredients)
      if (normalizeSearch(s).isNotEmpty) normalizeSearch(s),
  ];
  if (banned.isEmpty) return const [];
  final result = <String>[];
  for (final ing in recipe.ingredients) {
    final name = normalizeSearch(ing.name);
    if (banned.any(name.contains) && !result.contains(ing.name)) {
      result.add(ing.name);
    }
  }
  return result;
}
