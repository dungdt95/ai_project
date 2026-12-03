import '../core/utils/grocery_category.dart';
import '../core/utils/pantry_logic.dart';
import '../core/utils/quantity_format.dart';
import 'meal_plan_entry.dart';
import 'pantry_item.dart';
import 'pantry_ranking.dart';
import 'recipe.dart';

/// Ghi chú gắn vào đơn vị khi cùng tên có bản có số và bản "vừa đủ".
const String shoppingExtraNote = '+ vừa đủ';

/// Một dòng đi chợ do [buildShoppingList] gộp ra (chưa lưu DB).
class ShoppingLine {
  const ShoppingLine({
    required this.name,
    required this.quantity,
    required this.unit,
    required this.category,
    required this.inPantry,
  });

  final String name;
  final double? quantity;
  final String unit;
  final GroceryCategory category;

  /// Tủ lạnh đã có món khớp tên (không trừ lượng).
  final bool inPantry;
}

/// Khoá gộp: chữ thường GIỮ DẤU, gộp khoảng trắng (không bỏ dấu, kẻo cộng nhầm "cá" với "cà").
String shoppingNameKey(String name) =>
    name.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');

bool isInPantry(String name, List<PantryItem> pantry, [DateTime? now]) {
  for (final p in pantry) {
    if (now != null &&
        expiryStatus(p.expiresAtMs, now) == ExpiryStatus.expired) {
      continue;
    }
    if (pantryNameMatches(p.name, name)) return true;
  }
  return false;
}

class _Acc {
  _Acc(this.unit, this.base);
  final String unit; // đơn vị hiển thị (đã chuẩn hoá nếu là g/ml)
  final String? base; // 'g' | 'ml' khi là đơn vị đo lường
  double sum = 0;
}

class _Group {
  _Group(this.name);
  final String name;
  final Map<String, _Acc> units = {};
  String? nullUnit;
}

(String key, String unit, String? base, double factor) _normalizeUnit(
  String raw,
) {
  final u = raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  switch (u) {
    case 'g':
      return ('g', 'g', 'g', 1);
    case 'kg':
      return ('g', 'g', 'g', 1000);
    case 'ml':
      return ('ml', 'ml', 'ml', 1);
    case 'l' || 'lít':
      return ('ml', 'ml', 'ml', 1000);
    default:
      return (u, raw.trim(), null, 1);
  }
}

double _round2(double v) => (v * 100).round() / 100;

/// Gộp nguyên liệu của các món trong thực đơn thành danh sách đi chợ
/// (PLAN_PHASE2 §4.2). Thuần, không đụng DB.
///
/// - Quy theo `servings` của từng entry; món không còn trong [recipes] bị bỏ qua.
/// - Gộp theo (tên giữ dấu, đơn vị); g↔kg và ml↔l quy về g/ml rồi ≥ 1000 → kg/l.
/// - Bản `quantity == null` ghép vào dòng có số cùng tên (thêm "+ vừa đủ").
/// - Bỏ nguyên liệu tuỳ chọn. [now] != null → đồ trong tủ đã hết hạn không tính là "có sẵn".
List<ShoppingLine> buildShoppingList(
  List<MealPlanEntry> entries,
  List<Recipe> recipes,
  List<PantryItem> pantry, {
  DateTime? now,
}) {
  final byId = {for (final r in recipes) r.id: r};
  final groups = <String, _Group>{};
  for (final e in entries) {
    final recipe = byId[e.recipeId];
    if (recipe == null) continue;
    for (final ing in recipe.ingredients) {
      if (ing.isOptional) continue;
      final name = ing.name.trim();
      final key = shoppingNameKey(name);
      if (key.isEmpty) continue;
      final g = groups.putIfAbsent(key, () => _Group(name));
      final scaled = scaleQuantity(
        quantity: ing.quantity,
        unit: ing.unit,
        servings: e.servings,
        baseServings: recipe.baseServings,
      );
      if (scaled == null) {
        g.nullUnit ??= ing.unit.trim();
        continue;
      }
      final (ukey, unit, base, factor) = _normalizeUnit(ing.unit);
      g.units.putIfAbsent(ukey, () => _Acc(unit, base)).sum += scaled * factor;
    }
  }

  final lines = <ShoppingLine>[];
  for (final g in groups.values) {
    final category = categorizeIngredient(g.name);
    final inPantry = isInPantry(g.name, pantry, now);
    var first = true;
    for (final acc in g.units.values) {
      var qty = acc.sum;
      var unit = acc.unit;
      if (acc.base != null && qty >= 1000) {
        qty /= 1000;
        unit = acc.base == 'g' ? 'kg' : 'l';
      }
      if (first && g.nullUnit != null) {
        unit = unit.isEmpty ? shoppingExtraNote : '$unit $shoppingExtraNote';
      }
      first = false;
      lines.add(
        ShoppingLine(
          name: g.name,
          quantity: _round2(qty),
          unit: unit,
          category: category,
          inPantry: inPantry,
        ),
      );
    }
    if (g.units.isEmpty) {
      lines.add(
        ShoppingLine(
          name: g.name,
          quantity: null,
          unit: g.nullUnit ?? '',
          category: category,
          inPantry: inPantry,
        ),
      );
    }
  }
  lines.sort((a, b) {
    final c = a.category.index.compareTo(b.category.index);
    if (c != 0) return c;
    if (a.inPantry != b.inPantry) return a.inPantry ? 1 : -1;
    final n = a.name.compareTo(b.name);
    return n != 0 ? n : a.unit.compareTo(b.unit);
  });
  return lines;
}

/// "250 g", "3 quả"; "vừa đủ" khi không có số và không có đơn vị.
String shoppingAmountText(double? quantity, String unit) {
  final t = formatQuantity(quantity, unit);
  return t.isEmpty ? 'vừa đủ' : t;
}
