import '../../core/utils/json_helpers.dart';

class Tactic {
  final int? id;
  final String name;
  final String rarity; // 'Cam' | 'Tím' | 'Địch'
  final String type; // 'Chủ Động' | 'Chỉ Huy' | 'Bị Động' | 'Truy Kích'
  final String
      category; // 'Binh Đao' | 'Mưu Lược' | 'Trị Liệu' | 'Phòng Thủ' | 'Hỗ Trợ' | 'Văn Võ'
  final String rate;
  final String effect;
  final bool isOwned;

  const Tactic({
    this.id,
    required this.name,
    this.rarity = 'Cam',
    this.type = 'Chủ Động',
    this.category = 'Binh Đao',
    this.rate = '50%',
    this.effect = '',
    this.isOwned = true,
  });

  factory Tactic.fromJson(Map<String, dynamic> json) {
    final name = readString(json, 'name').trim();
    if (name.isEmpty) {
      throw const FormatException('Thiếu tên chiến pháp.');
    }
    return Tactic(
      id: json['id'] is int ? json['id'] as int : null,
      name: name,
      rarity: readString(json, 'rarity', fallback: 'Cam'),
      type: readString(json, 'type', fallback: 'Chủ Động'),
      category: readString(json, 'category', fallback: 'Binh Đao'),
      rate: readString(json, 'rate', fallback: '100%'),
      effect: readString(json, 'effect'),
      isOwned: readBool(json, 'isOwned',
          fallback: readBool(json, 'is_owned', fallback: true)),
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'rarity': rarity,
        'type': type,
        'category': category,
        'rate': rate,
        'effect': effect,
        'is_owned': isOwned ? 1 : 0,
      };

  Map<String, dynamic> toJson() => {
        'name': name,
        'rarity': rarity,
        'type': type,
        'category': category,
        'rate': rate,
        'effect': effect,
        'isOwned': isOwned,
      };

  Tactic copyWith({
    int? id,
    String? name,
    String? rarity,
    String? type,
    String? category,
    String? rate,
    String? effect,
    bool? isOwned,
  }) {
    return Tactic(
      id: id ?? this.id,
      name: name ?? this.name,
      rarity: rarity ?? this.rarity,
      type: type ?? this.type,
      category: category ?? this.category,
      rate: rate ?? this.rate,
      effect: effect ?? this.effect,
      isOwned: isOwned ?? this.isOwned,
    );
  }
}
