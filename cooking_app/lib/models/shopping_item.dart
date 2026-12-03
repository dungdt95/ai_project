import '../core/utils/grocery_category.dart';

enum ShoppingSource {
  plan('plan'),
  manual('manual');

  const ShoppingSource(this.code);
  final String code;

  static ShoppingSource fromCode(Object? c) =>
      c == 'plan' ? ShoppingSource.plan : ShoppingSource.manual;
}

/// Một dòng danh sách đi chợ (bảng `shopping_items`).
class ShoppingItem {
  const ShoppingItem({
    required this.id,
    required this.name,
    required this.nameKey,
    this.quantity,
    this.unit = '',
    required this.category,
    this.checked = false,
    required this.source,
    required this.createdAtMs,
  });

  final String id;
  final String name;
  final String nameKey;
  final double? quantity;
  final String unit;
  final GroceryCategory category;
  final bool checked;
  final ShoppingSource source;
  final int createdAtMs;

  ShoppingItem copyWith({bool? checked}) => ShoppingItem(
    id: id,
    name: name,
    nameKey: nameKey,
    quantity: quantity,
    unit: unit,
    category: category,
    checked: checked ?? this.checked,
    source: source,
    createdAtMs: createdAtMs,
  );

  Map<String, Object?> toRow() => {
    'id': id,
    'name': name,
    'name_key': nameKey,
    'quantity': quantity,
    'unit': unit,
    'category': category.code,
    'checked': checked ? 1 : 0,
    'source': source.code,
    'created_at_ms': createdAtMs,
  };

  static ShoppingItem? fromRow(Map<String, Object?> row) {
    final id = row['id'];
    final name = row['name'];
    final key = row['name_key'];
    final created = row['created_at_ms'];
    if (id is! String || name is! String || key is! String || created is! int) {
      return null;
    }
    final q = row['quantity'];
    final unit = row['unit'];
    return ShoppingItem(
      id: id,
      name: name,
      nameKey: key,
      quantity: q is num ? q.toDouble() : null,
      unit: unit is String ? unit : '',
      category: GroceryCategory.fromCode(row['category']),
      checked: row['checked'] == 1,
      source: ShoppingSource.fromCode(row['source']),
      createdAtMs: created,
    );
  }
}
