import 'package:cooking_app/models/meal_plan_entry.dart';
import 'package:cooking_app/models/pantry_item.dart';
import 'package:cooking_app/core/utils/grocery_category.dart';
import 'package:cooking_app/core/utils/meal_time.dart';
import 'package:cooking_app/models/recipe.dart';
import 'package:cooking_app/models/shopping_item.dart';
import 'package:cooking_app/models/shopping_list_builder.dart';
import 'package:cooking_app/models/shopping_text.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

Map<String, Object?> ing(
  String name,
  double? q,
  String unit, {
  bool optional = false,
}) => {
  'name': name,
  'quantity': q,
  'unit': unit,
  'isOptional': optional,
  'substituteHint': null,
};

Recipe recipe(
  String id,
  List<Map<String, Object?>> ingredients, {
  int base = 4,
}) => testRecipe(
  id: id,
  title: id,
  overrides: {'ingredients': ingredients, 'baseServings': base},
);

MealPlanEntry entry(
  String recipeId, {
  int servings = 4,
  String date = '2026-12-03',
}) => MealPlanEntry(
  id: '$recipeId-$date-$servings',
  date: date,
  meal: MealType.dinner,
  recipeId: recipeId,
  servings: servings,
  createdAtMs: 0,
);

PantryItem pantryItem(String name, {int? expiresAtMs}) => PantryItem(
  id: name,
  name: name,
  nameKey: name,
  category: GroceryCategory.khac,
  addedAtMs: 0,
  expiresAtMs: expiresAtMs,
);

ShoppingLine? find(List<ShoppingLine> l, String name, [String? unit]) {
  for (final x in l) {
    if (x.name == name && (unit == null || x.unit == unit)) return x;
  }
  return null;
}

void main() {
  test('scale theo servings của entry', () {
    final r = recipe('a', [
      ing('Thịt ba chỉ', 500, 'g'),
      ing('Trứng vịt', 4, 'quả'),
    ]);
    final list = buildShoppingList([entry('a', servings: 8)], [r], const []);
    expect(find(list, 'Thịt ba chỉ')!.quantity, 1);
    expect(find(list, 'Thịt ba chỉ')!.unit, 'kg');
    expect(find(list, 'Trứng vịt')!.quantity, 8);
  });

  test(
    'gộp cùng tên + cùng đơn vị giữa các món (không phân biệt hoa/thường)',
    () {
      final a = recipe('a', [ing('Hành lá', 20, 'g')]);
      final b = recipe('b', [ing('hành lá', 30, 'g')]);
      final list = buildShoppingList(
        [entry('a'), entry('b')],
        [a, b],
        const [],
      );
      expect(list.length, 1);
      expect(list.single.quantity, 50);
      expect(list.single.unit, 'g');
    },
  );

  test('khác đơn vị không quy đổi: giữ các dòng riêng', () {
    final a = recipe('a', [ing('Tỏi', 3, 'tép')]);
    final b = recipe('b', [ing('Tỏi', 1, 'củ')]);
    final list = buildShoppingList([entry('a'), entry('b')], [a, b], const []);
    expect(list.length, 2);
    expect(find(list, 'Tỏi', 'tép')!.quantity, 3);
    expect(find(list, 'Tỏi', 'củ')!.quantity, 1);
  });

  test('g + kg cộng được, ≥ 1000 g đổi sang kg; < 1000 giữ g', () {
    final a = recipe('a', [ing('Thịt heo', 600, 'g')]);
    final b = recipe('b', [ing('Thịt heo', 0.7, 'kg')]);
    final list = buildShoppingList([entry('a'), entry('b')], [a, b], const []);
    expect(list.length, 1);
    expect(list.single.quantity, 1.3);
    expect(list.single.unit, 'kg');

    final c = recipe('c', [ing('Đường', 0.2, 'kg')]);
    final d = recipe('d', [ing('Đường', 300, 'g')]);
    final l2 = buildShoppingList([entry('c'), entry('d')], [c, d], const []);
    expect(l2.single.quantity, 500);
    expect(l2.single.unit, 'g');
  });

  test('ml + l cộng được và định dạng lại', () {
    final a = recipe('a', [ing('Nước dừa', 400, 'ml')]);
    final b = recipe('b', [ing('Nước dừa', 1, 'l')]);
    final list = buildShoppingList([entry('a'), entry('b')], [a, b], const []);
    expect(list.single.quantity, 1.4);
    expect(list.single.unit, 'l');
  });

  test('quantity null + bản có số: giữ bản có số kèm "+ vừa đủ"', () {
    final a = recipe('a', [ing('Muối', 5, 'g')]);
    final b = recipe('b', [ing('Muối', null, 'vừa đủ')]);
    final list = buildShoppingList([entry('a'), entry('b')], [a, b], const []);
    expect(list.length, 1);
    expect(list.single.quantity, 5);
    expect(list.single.unit, 'g $shoppingExtraNote');
    // Thứ tự món không ảnh hưởng.
    final rev = buildShoppingList([entry('b'), entry('a')], [a, b], const []);
    expect(rev.single.unit, 'g $shoppingExtraNote');
  });

  test('tất cả null: một dòng không số, giữ đơn vị gốc', () {
    final a = recipe('a', [ing('Tiêu', null, 'vừa đủ')]);
    final b = recipe('b', [ing('Tiêu', null, 'vừa đủ')]);
    final list = buildShoppingList([entry('a'), entry('b')], [a, b], const []);
    expect(list.length, 1);
    expect(list.single.quantity, isNull);
    expect(list.single.unit, 'vừa đủ');
    expect(shoppingAmountText(null, ''), 'vừa đủ');
  });

  test('bỏ nguyên liệu tuỳ chọn', () {
    final a = recipe('a', [
      ing('Thịt gà', 300, 'g'),
      ing('Ớt', 2, 'quả', optional: true),
    ]);
    final list = buildShoppingList([entry('a')], [a], const []);
    expect(list.map((l) => l.name), ['Thịt gà']);
  });

  test('nhóm theo khu vực và sắp theo thứ tự nhóm', () {
    final a = recipe('a', [
      ing('Nước mắm', 2, 'thìa'),
      ing('Cà chua', 2, 'quả'),
      ing('Thịt bò', 200, 'g'),
      ing('Đậu hũ', 2, 'bìa'),
    ]);
    final list = buildShoppingList([entry('a')], [a], const []);
    expect(find(list, 'Cà chua')!.category, GroceryCategory.rauCu);
    expect(find(list, 'Thịt bò')!.category, GroceryCategory.thitCa);
    expect(find(list, 'Nước mắm')!.category, GroceryCategory.kho);
    expect(find(list, 'Đậu hũ')!.category, GroceryCategory.suaDongLanh);
    final order = list.map((l) => l.category.index).toList();
    expect(order, [...order]..sort());
  });

  test('đánh dấu tủ lạnh có sẵn, xếp cuối nhóm; không trừ lượng', () {
    final a = recipe('a', [
      ing('Cà chua', 3, 'quả'),
      ing('Hành tây', 1, 'củ'),
      ing('Bí đỏ', 200, 'g'),
    ]);
    final list = buildShoppingList([entry('a')], [a], [pantryItem('Cà chua')]);
    expect(find(list, 'Cà chua')!.inPantry, isTrue);
    expect(find(list, 'Cà chua')!.quantity, 3);
    expect(find(list, 'Hành tây')!.inPantry, isFalse);
    final rau = list.where((l) => l.category == GroceryCategory.rauCu).toList();
    expect(rau.last.name, 'Cà chua');
  });

  test('đồ trong tủ đã hết hạn không tính là có sẵn khi truyền now', () {
    final a = recipe('a', [ing('Cà chua', 3, 'quả')]);
    final now = DateTime(2026, 12, 3);
    final expired = pantryItem(
      'Cà chua',
      expiresAtMs: DateTime(2026, 12, 1).millisecondsSinceEpoch,
    );
    expect(
      buildShoppingList([entry('a')], [a], [expired], now: now).single.inPantry,
      isFalse,
    );
    expect(
      buildShoppingList([entry('a')], [a], [expired]).single.inPantry,
      isTrue,
    );
  });

  test('"cá" và "cà chua" không bị gộp, không bị đánh dấu nhầm', () {
    final a = recipe('a', [ing('Cá', 1, 'con'), ing('Cà chua', 1, 'con')]);
    final b = recipe('b', [ing('Cà', 2, 'con')]);
    final list = buildShoppingList([entry('a'), entry('b')], [a, b], [
      pantryItem('Cá'),
    ]);
    expect(list.length, 3);
    expect(find(list, 'Cá')!.quantity, 1);
    expect(find(list, 'Cá')!.inPantry, isTrue);
    expect(find(list, 'Cà chua')!.inPantry, isFalse);
    expect(find(list, 'Cà')!.quantity, 2);
  });

  test('món đã bị xoá khỏi thư viện bị bỏ qua an toàn', () {
    final a = recipe('a', [ing('Thịt gà', 300, 'g')]);
    final list = buildShoppingList(
      [entry('a'), entry('da-xoa'), entry('cung-da-xoa')],
      [a],
      const [],
    );
    expect(list.single.name, 'Thịt gà');
    expect(buildShoppingList([entry('da-xoa')], [a], const []), isEmpty);
    expect(buildShoppingList(const [], [a], const []), isEmpty);
  });

  test('cùng một món đặt hai lần với số người khác nhau thì cộng lại', () {
    final a = recipe('a', [ing('Thịt gà', 400, 'g')]);
    final list = buildShoppingList(
      [entry('a', servings: 4), entry('a', servings: 2, date: '2026-12-04')],
      [a],
      const [],
    );
    expect(list.single.quantity, 600);
  });

  group('buildShoppingShareText', () {
    ShoppingItem item(
      String name,
      double? q,
      String unit,
      GroceryCategory c, {
      bool checked = false,
    }) => ShoppingItem(
      id: name,
      name: name,
      nameKey: name,
      quantity: q,
      unit: unit,
      category: c,
      checked: checked,
      source: ShoppingSource.plan,
      createdAtMs: 0,
    );

    test('nhóm + ô ☐, bỏ dòng đã tick, ghi chú tủ lạnh', () {
      final text = buildShoppingShareText([
        item('Cà chua', 3, 'quả', GroceryCategory.rauCu),
        item('Thịt gà', 500, 'g', GroceryCategory.thitCa),
        item('Muối', null, 'vừa đủ', GroceryCategory.kho),
        item('Hành', 1, 'bó', GroceryCategory.rauCu, checked: true),
      ], inPantry: (i) => i.name == 'Cà chua');
      expect(text, contains('Danh sách đi chợ'));
      expect(text, contains('RAU CỦ, TRÁI CÂY'));
      expect(text, contains('☐ Cà chua - 3 quả (tủ lạnh có sẵn)'));
      expect(text, contains('☐ Thịt gà - 500 g'));
      expect(text, contains('☐ Muối - vừa đủ'));
      expect(text, isNot(contains('Hành')));
      expect(text.indexOf('RAU CỦ'), lessThan(text.indexOf('THỊT, CÁ')));
    });

    test('không còn gì cần mua → chuỗi rỗng', () {
      expect(buildShoppingShareText(const []), '');
      expect(
        buildShoppingShareText([
          item('Hành', 1, 'bó', GroceryCategory.rauCu, checked: true),
        ]),
        '',
      );
    });
  });
}
