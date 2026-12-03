import 'package:cooking_app/core/utils/grocery_category.dart';
import 'package:cooking_app/core/utils/pantry_logic.dart';
import 'package:cooking_app/core/utils/vn_text.dart';
import 'package:cooking_app/models/pantry_item.dart';
import 'package:cooking_app/models/pantry_ranking.dart';
import 'package:cooking_app/models/recipe.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

Map<String, Object?> ing(String name, {bool optional = false}) => {
  'name': name,
  'quantity': 1,
  'unit': 'cái',
  'isOptional': optional,
  'substituteHint': null,
};

Recipe recipe(String id, String title, List<Map<String, Object?>> ings) =>
    testRecipe(id: id, title: title, overrides: {'ingredients': ings});

void main() {
  final now = DateTime(2026, 12, 3, 9);

  PantryItem item(String name, {int? expiresInDays}) => PantryItem(
    id: name,
    name: name,
    nameKey: normalizeSearch(name),
    category: categorizeIngredient(name),
    addedAtMs: 0,
    expiresAtMs: expiresInDays == null
        ? null
        : expiryMsFromDays(expiresInDays, now),
  );

  test('tủ trống -> rỗng', () {
    expect(
      rankRecipesByPantry(
        [
          recipe('a', 'A', [ing('Trứng gà')]),
        ],
        [],
        now,
      ),
      isEmpty,
    );
  });

  test('tủ "trứng" khớp "Trứng gà"; hiển thị thiếu', () {
    final r = recipe('a', 'Trứng chiên hành', [
      ing('Trứng gà'),
      ing('Hành lá'),
    ]);
    final out = rankRecipesByPantry([r], [item('trứng')], now);
    expect(out, hasLength(1));
    expect(out.first.have, 1);
    expect(out.first.total, 2);
    expect(out.first.missing, ['Hành lá']);
    expect(out.first.summary, 'Có 1/2 nguyên liệu · thiếu: Hành lá');
  });

  test('khớp hai chiều: tủ "cà chua bi" khớp công thức "Cà chua"', () {
    final r = recipe('a', 'Canh cà', [ing('Cà chua'), ing('Hành lá')]);
    final out = rankRecipesByPantry([r], [item('cà chua bi')], now);
    expect(out.single.have, 1);
  });

  test('bỏ qua nguyên liệu tuỳ chọn và gia vị khô (nhóm kho)', () {
    final r = recipe('a', 'Thịt kho', [
      ing('Thịt ba chỉ'),
      ing('Nước mắm'),
      ing('Đường'),
      ing('Ớt', optional: true),
    ]);
    final out = rankRecipesByPantry([r], [item('thịt ba chỉ')], now);
    expect(out.single.total, 1);
    expect(out.single.have, 1);
    expect(out.single.missing, isEmpty);
    expect(out.single.summary, 'Có 1/1 nguyên liệu');
  });

  test('ngưỡng 0,5: đúng 0,5 được, dưới 0,5 bị loại', () {
    final half = recipe('h', 'Nửa', [ing('Trứng gà'), ing('Hành lá')]);
    final less = recipe('l', 'Ít', [
      ing('Trứng gà'),
      ing('Hành lá'),
      ing('Cà chua'),
    ]);
    final out = rankRecipesByPantry([half, less], [item('trứng')], now);
    expect([for (final s in out) s.recipe.id], ['h']);
  });

  // Hành vi cũ (bỏ từ < 3 ký tự) làm "gà", "cá", "bò" không bao giờ khớp: đã sửa.
  test('từ ngắn tiếng Việt vẫn khớp: gà, cá, bò', () {
    final r = recipe('a', 'A', [ing('Gà ta')]);
    expect(rankRecipesByPantry([r], [item('gà')], now), hasLength(1));
    expect(pantryNameMatches('cá', 'Cá lóc cắt khúc'), isTrue);
    expect(pantryNameMatches('bò', 'Thịt bò thăn'), isTrue);
  });

  test('khớp theo từ nguyên vẹn, giữ dấu: không nhầm cá/cà, bò/bột', () {
    expect(pantryNameMatches('cá', 'Cà chua'), isFalse);
    expect(pantryNameMatches('cà chua', 'Cá lóc'), isFalse);
    expect(pantryNameMatches('bò', 'Bột bắp'), isFalse);
    expect(pantryNameMatches('tôm', 'Tôm thẻ'), isTrue);
    expect(pantryNameMatches('thịt ba chỉ', 'Thịt heo xay'), isFalse);
    expect(pantryNameMatches('Thịt heo', 'Thịt heo xay'), isTrue);
    expect(pantryNameMatches('ngò', 'Ngò om, ngò gai'), isTrue);
  });

  test('tên gõ không dấu thì so không dấu', () {
    expect(pantryNameMatches('trung', 'Trứng gà'), isTrue);
    expect(pantryNameMatches('ga', 'Đùi gà chặt miếng'), isTrue);
  });

  test('món chỉ có gia vị/tuỳ chọn (không có nguyên liệu chính) bị bỏ', () {
    final r = recipe('a', 'Nước chấm', [
      ing('Nước mắm'),
      ing('Ớt', optional: true),
    ]);
    expect(rankRecipesByPantry([r], [item('trứng')], now), isEmpty);
  });

  test('đồ sắp hết hạn được cộng 0,3 và xếp lên trước', () {
    final a = recipe('a', 'A trứng', [ing('Trứng gà')]);
    final b = recipe('b', 'B rau', [ing('Rau muống')]);
    final pantry = [
      item('trứng', expiresInDays: 10),
      item('rau muống', expiresInDays: 1),
    ];
    final out = rankRecipesByPantry([a, b], pantry, now);
    expect([for (final s in out) s.recipe.id], ['b', 'a']);
    expect(out.first.usesExpiring, isTrue);
    expect(out.first.score, closeTo(1.3, 1e-9));
    expect(out.last.score, closeTo(1.0, 1e-9));
  });

  test('đồ đã hết hạn không tính là "có"', () {
    final r = recipe('a', 'A', [ing('Trứng gà')]);
    expect(
      rankRecipesByPantry([r], [item('trứng', expiresInDays: -1)], now),
      isEmpty,
    );
  });

  test('tối đa 10 món, điểm bằng nhau xếp theo tên', () {
    final rs = [
      for (var i = 0; i < 12; i++)
        recipe('r$i', 'Món ${String.fromCharCode(65 + i)}', [ing('Trứng gà')]),
    ];
    final out = rankRecipesByPantry(rs, [item('trứng')], now);
    expect(out, hasLength(10));
    expect(out.first.recipe.title, 'Món A');
  });
}
