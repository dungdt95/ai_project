import '../core/utils/grocery_category.dart';
import '../core/utils/pantry_logic.dart';
import '../core/utils/vn_text.dart';
import 'pantry_item.dart';
import 'recipe.dart';

/// Một món có thể nấu từ tủ lạnh, kèm nguyên liệu còn thiếu.
class PantrySuggestion {
  const PantrySuggestion({
    required this.recipe,
    required this.have,
    required this.total,
    required this.missing,
    required this.usesExpiring,
    required this.score,
  });

  final Recipe recipe;
  final int have;
  final int total;
  final List<String> missing;
  final bool usesExpiring;
  final double score;

  /// "Có 3/4 nguyên liệu · thiếu: hành lá"
  String get summary {
    final base = 'Có $have/$total nguyên liệu';
    return missing.isEmpty ? base : '$base · thiếu: ${missing.join(', ')}';
  }
}

const double minPantryCoverage = 0.5;
const double expiringBonus = 0.3;
const int maxPantrySuggestions = 10;

/// Tách từ chữ thường, giữ dấu (dấu câu/ngoặc thành khoảng trắng).
List<String> _words(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true), ' ')
    .trim()
    .split(' ')
    .where((w) => w.isNotEmpty)
    .toList();

bool _hasDiacritics(String s) => removeDiacritics(s) != s.toLowerCase();

/// [inner] là một dãy từ liên tiếp nằm trong [outer].
bool _containsRun(List<String> outer, List<String> inner) {
  if (inner.isEmpty || inner.length > outer.length) return false;
  for (var i = 0; i + inner.length <= outer.length; i++) {
    var ok = true;
    for (var j = 0; j < inner.length; j++) {
      if (outer[i + j] != inner[j]) {
        ok = false;
        break;
      }
    }
    if (ok) return true;
  }
  return false;
}

/// Khớp tên đồ trong tủ với tên nguyên liệu theo **từ nguyên vẹn**: một bên là
/// dãy từ liên tiếp của bên kia ("gà" khớp "Đùi gà chặt miếng", "cà chua bi"
/// khớp "Cà chua"). Giữ dấu để "cá" không khớp "cà chua"; chỉ so không dấu khi
/// một trong hai tên được gõ không dấu.
bool pantryNameMatches(String pantryName, String ingredientName) {
  final accentAware =
      _hasDiacritics(pantryName) && _hasDiacritics(ingredientName);
  final a = _words(accentAware ? pantryName : removeDiacritics(pantryName));
  final b = _words(
    accentAware ? ingredientName : removeDiacritics(ingredientName),
  );
  return _containsRun(b, a) || _containsRun(a, b);
}

/// Gợi ý món từ tủ lạnh (PLAN_PHASE2 §3.2), thuần và offline.
/// Bỏ qua nguyên liệu tuỳ chọn và nhóm "kho" (gia vị coi như luôn có). Đồ đã
/// quá hạn không được tính là "có".
List<PantrySuggestion> rankRecipesByPantry(
  List<Recipe> recipes,
  List<PantryItem> pantry,
  DateTime now,
) {
  final usable = [
    for (final p in pantry)
      if (expiryStatus(p.expiresAtMs, now) != ExpiryStatus.expired) p,
  ];
  if (usable.isEmpty) return const [];
  final results = <PantrySuggestion>[];
  for (final r in recipes) {
    var total = 0;
    var have = 0;
    var usesExpiring = false;
    final missing = <String>[];
    for (final ing in r.ingredients) {
      if (ing.isOptional) continue;
      if (categorizeIngredient(ing.name) == GroceryCategory.kho) continue;
      total++;
      final matches = [
        for (final p in usable)
          if (pantryNameMatches(p.name, ing.name)) p,
      ];
      if (matches.isEmpty) {
        missing.add(ing.name);
        continue;
      }
      have++;
      if (matches.any(
        (p) => expiryStatus(p.expiresAtMs, now) == ExpiryStatus.soon,
      )) {
        usesExpiring = true;
      }
    }
    if (total == 0) continue;
    final coverage = have / total;
    if (coverage < minPantryCoverage) continue;
    results.add(
      PantrySuggestion(
        recipe: r,
        have: have,
        total: total,
        missing: missing,
        usesExpiring: usesExpiring,
        score: coverage + (usesExpiring ? expiringBonus : 0),
      ),
    );
  }
  results.sort((a, b) {
    final c = b.score.compareTo(a.score);
    return c != 0 ? c : a.recipe.title.compareTo(b.recipe.title);
  });
  return results.length > maxPantrySuggestions
      ? results.sublist(0, maxPantrySuggestions)
      : results;
}
