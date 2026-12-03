import '../core/utils/grocery_category.dart';

/// Một món đồ trong tủ lạnh (bảng `pantry_items`).
class PantryItem {
  const PantryItem({
    required this.id,
    required this.name,
    required this.nameKey,
    this.quantity,
    this.unit = '',
    required this.category,
    required this.addedAtMs,
    this.expiresAtMs,
    this.notificationId,
  });

  final String id;
  final String name;

  /// `normalizeSearch(name)`: dùng để bỏ trùng và đối chiếu công thức.
  final String nameKey;
  final double? quantity;
  final String unit;
  final GroceryCategory category;
  final int addedAtMs;

  /// 00:00 (giờ địa phương) của ngày hết hạn; null = không rõ hạn.
  final int? expiresAtMs;
  final int? notificationId;

  PantryItem copyWith({
    String? name,
    String? nameKey,
    Object? quantity = _keep,
    String? unit,
    GroceryCategory? category,
    Object? expiresAtMs = _keep,
    Object? notificationId = _keep,
  }) => PantryItem(
    id: id,
    name: name ?? this.name,
    nameKey: nameKey ?? this.nameKey,
    quantity: identical(quantity, _keep) ? this.quantity : quantity as double?,
    unit: unit ?? this.unit,
    category: category ?? this.category,
    addedAtMs: addedAtMs,
    expiresAtMs: identical(expiresAtMs, _keep)
        ? this.expiresAtMs
        : expiresAtMs as int?,
    notificationId: identical(notificationId, _keep)
        ? this.notificationId
        : notificationId as int?,
  );

  static const Object _keep = Object();

  Map<String, Object?> toRow() => {
    'id': id,
    'name': name,
    'name_key': nameKey,
    'quantity': quantity,
    'unit': unit,
    'category': category.code,
    'added_at_ms': addedAtMs,
    'expires_at_ms': expiresAtMs,
    'notification_id': notificationId,
  };

  /// Dòng DB sai kiểu → trả null (bỏ qua dòng, không làm lỗi cả danh sách).
  static PantryItem? fromRow(Map<String, Object?> row) {
    final id = row['id'];
    final name = row['name'];
    final key = row['name_key'];
    final added = row['added_at_ms'];
    if (id is! String || name is! String || key is! String || added is! int) {
      return null;
    }
    final q = row['quantity'];
    final unit = row['unit'];
    final exp = row['expires_at_ms'];
    final nid = row['notification_id'];
    return PantryItem(
      id: id,
      name: name,
      nameKey: key,
      quantity: q is num ? q.toDouble() : null,
      unit: unit is String ? unit : '',
      category: GroceryCategory.fromCode(row['category']),
      addedAtMs: added,
      expiresAtMs: exp is int ? exp : null,
      notificationId: nid is int ? nid : null,
    );
  }
}
