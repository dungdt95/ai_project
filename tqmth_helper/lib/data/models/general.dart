import '../../core/utils/json_helpers.dart';

class General {
  final int? id;
  final String name;
  final String faction;
  final String troopType;
  final String gender;
  final int level;
  final int stars;
  final String role;
  final String statFocus;
  final String signatureTactic;
  final String signatureDesc;
  final bool isOwned;

  const General({
    this.id,
    required this.name,
    required this.faction,
    required this.troopType,
    this.gender = 'M',
    this.level = 50,
    this.stars = 0,
    this.role = '',
    this.statFocus = 'vo',
    this.signatureTactic = '',
    this.signatureDesc = '',
    this.isOwned = true,
  });

  factory General.fromJson(Map<String, dynamic> json) {
    final name = readString(json, 'name').trim();
    if (name.isEmpty) {
      throw const FormatException('Thiếu tên tướng.');
    }
    return General(
      id: json['id'] is int ? json['id'] as int : null,
      name: name,
      faction: readString(json, 'faction', fallback: 'Quần'),
      troopType: readString(json, 'troopType',
          fallback: readString(json, 'troop_type', fallback: 'Thương')),
      gender: readString(json, 'gender', fallback: 'M'),
      level: readInt(json, 'level', fallback: 50),
      stars: readInt(json, 'stars', fallback: 0),
      role: readString(json, 'role'),
      statFocus: readString(json, 'statFocus',
          fallback: readString(json, 'stat_focus', fallback: 'vo')),
      signatureTactic: readString(json, 'signatureTactic',
          fallback: readString(json, 'signature_tactic')),
      signatureDesc: readString(json, 'signatureDesc',
          fallback: readString(json, 'signature_desc')),
      isOwned: readBool(json, 'isOwned',
          fallback: readBool(json, 'is_owned', fallback: true)),
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'faction': faction,
        'troop_type': troopType,
        'gender': gender,
        'level': level,
        'stars': stars,
        'role': role,
        'stat_focus': statFocus,
        'signature_tactic': signatureTactic,
        'signature_desc': signatureDesc,
        'is_owned': isOwned ? 1 : 0,
      };

  Map<String, dynamic> toJson() => {
        'name': name,
        'faction': faction,
        'troopType': troopType,
        'gender': gender,
        'level': level,
        'stars': stars,
        'role': role,
        'statFocus': statFocus,
        'signatureTactic': signatureTactic,
        'signatureDesc': signatureDesc,
        'isOwned': isOwned,
      };

  General copyWith({
    int? id,
    String? name,
    String? faction,
    String? troopType,
    String? gender,
    int? level,
    int? stars,
    String? role,
    String? statFocus,
    String? signatureTactic,
    String? signatureDesc,
    bool? isOwned,
  }) {
    return General(
      id: id ?? this.id,
      name: name ?? this.name,
      faction: faction ?? this.faction,
      troopType: troopType ?? this.troopType,
      gender: gender ?? this.gender,
      level: level ?? this.level,
      stars: stars ?? this.stars,
      role: role ?? this.role,
      statFocus: statFocus ?? this.statFocus,
      signatureTactic: signatureTactic ?? this.signatureTactic,
      signatureDesc: signatureDesc ?? this.signatureDesc,
      isOwned: isOwned ?? this.isOwned,
    );
  }
}
