import '../../core/utils/json_helpers.dart';

class GearItem {
  final int? id;
  final String name;
  final String rarity;
  final String stat1Name;
  final double stat1Value;
  final String stat2Name;
  final double stat2Value;
  final String special;
  final String equippedBy;

  const GearItem({
    this.id,
    required this.name,
    this.rarity = 'Cam',
    this.stat1Name = 'Võ',
    this.stat1Value = 0,
    this.stat2Name = 'Thống',
    this.stat2Value = 0,
    this.special = '',
    this.equippedBy = '',
  });

  factory GearItem.fromJson(Map<String, dynamic> json) {
    final name = readString(json, 'name').trim();
    if (name.isEmpty) {
      throw const FormatException('Thiếu tên trang bị.');
    }
    return GearItem(
      id: json['id'] is int ? json['id'] as int : null,
      name: name,
      rarity: readString(json, 'rarity', fallback: 'Cam'),
      stat1Name: readString(json, 'stat1Name',
          fallback: readString(json, 'stat1_name', fallback: 'Võ')),
      stat1Value: readDouble(json, 'stat1Value',
          fallback: readDouble(json, 'stat1_value')),
      stat2Name: readString(json, 'stat2Name',
          fallback: readString(json, 'stat2_name', fallback: 'Thống')),
      stat2Value: readDouble(json, 'stat2Value',
          fallback: readDouble(json, 'stat2_value')),
      special: readString(json, 'special'),
      equippedBy: readString(json, 'equippedBy',
          fallback: readString(json, 'equipped_by')),
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'rarity': rarity,
        'stat1_name': stat1Name,
        'stat1_value': stat1Value,
        'stat2_name': stat2Name,
        'stat2_value': stat2Value,
        'special': special,
        'equipped_by': equippedBy,
      };

  Map<String, dynamic> toJson() => {
        'name': name,
        'rarity': rarity,
        'stat1Name': stat1Name,
        'stat1Value': stat1Value,
        'stat2Name': stat2Name,
        'stat2Value': stat2Value,
        'special': special,
        'equippedBy': equippedBy,
      };

  List<String> get specialList => special
      .split(RegExp(r'[·,|/]'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty && e != '—' && e != '-')
      .toList();

  GearItem copyWith({
    int? id,
    String? name,
    String? rarity,
    String? stat1Name,
    double? stat1Value,
    String? stat2Name,
    double? stat2Value,
    String? special,
    String? equippedBy,
  }) {
    return GearItem(
      id: id ?? this.id,
      name: name ?? this.name,
      rarity: rarity ?? this.rarity,
      stat1Name: stat1Name ?? this.stat1Name,
      stat1Value: stat1Value ?? this.stat1Value,
      stat2Name: stat2Name ?? this.stat2Name,
      stat2Value: stat2Value ?? this.stat2Value,
      special: special ?? this.special,
      equippedBy: equippedBy ?? this.equippedBy,
    );
  }
}
