/// Tình trạng tài sản bàn giao (khóa lưu DB ở `room_assets.condition`).
class AssetCondition {
  static const String good = 'good';
  static const String worn = 'worn';
  static const String broken = 'broken';

  static const List<String> all = [good, worn, broken];

  static String label(String c) {
    switch (c) {
      case worn:
        return 'Cũ';
      case broken:
        return 'Hỏng';
      default:
        return 'Tốt';
    }
  }
}

/// Một tài sản bàn giao kèm phòng (điều hòa, giường, ...).
class RoomAsset {
  final int? id;
  final int roomId;
  final String name;
  final int quantity;
  final String condition;
  final String? notes;

  const RoomAsset({
    this.id,
    required this.roomId,
    required this.name,
    this.quantity = 1,
    this.condition = AssetCondition.good,
    this.notes,
  });

  String get conditionLabel => AssetCondition.label(condition);

  RoomAsset copyWith({
    int? id,
    int? roomId,
    String? name,
    int? quantity,
    String? condition,
    String? notes,
    bool clearNotes = false,
  }) {
    return RoomAsset(
      id: id ?? this.id,
      roomId: roomId ?? this.roomId,
      name: name ?? this.name,
      quantity: quantity ?? this.quantity,
      condition: condition ?? this.condition,
      notes: clearNotes ? null : (notes ?? this.notes),
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'room_id': roomId,
        'name': name,
        'quantity': quantity,
        'condition': condition,
        'notes': notes,
      };

  factory RoomAsset.fromMap(Map<String, dynamic> map) => RoomAsset(
        id: map['id'] as int?,
        roomId: (map['room_id'] as num?)?.toInt() ?? 0,
        name: (map['name'] as String?) ?? '',
        quantity: (map['quantity'] as num?)?.toInt() ?? 1,
        condition: (map['condition'] as String?) ?? AssetCondition.good,
        notes: map['notes'] as String?,
      );
}
