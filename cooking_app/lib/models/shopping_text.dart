import '../core/utils/grocery_category.dart';
import 'shopping_item.dart';
import 'shopping_list_builder.dart';

/// Văn bản chia sẻ qua Zalo/Messenger: nhóm theo khu vực, mỗi dòng "☐ tên - lượng".
/// Chỉ gồm dòng chưa tick; [inPantry] cho biết dòng được ghi chú "tủ lạnh có sẵn".
/// Trả chuỗi rỗng khi không còn gì cần mua.
String buildShoppingShareText(
  List<ShoppingItem> items, {
  bool Function(ShoppingItem item)? inPantry,
}) {
  final open = [
    for (final i in items)
      if (!i.checked) i,
  ];
  if (open.isEmpty) return '';
  final b = StringBuffer('Danh sách đi chợ');
  for (final c in GroceryCategory.values) {
    final group = [
      for (final i in open)
        if (i.category == c) i,
    ];
    if (group.isEmpty) continue;
    b
      ..writeln()
      ..writeln()
      ..write(c.label.toUpperCase());
    for (final i in group) {
      final amount = shoppingAmountText(i.quantity, i.unit);
      final note = (inPantry?.call(i) ?? false) ? ' (tủ lạnh có sẵn)' : '';
      b
        ..writeln()
        ..write('☐ ${i.name} - $amount$note');
    }
  }
  return b.toString();
}
