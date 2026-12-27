import 'dart:convert';
import '../../core/utils/json_helpers.dart';
import '../../domain/simulator/sim_models.dart';
import 'gear_item.dart';
import 'general.dart';
import 'horse_item.dart';

class TeamUnitSlot {
  final String generalName;
  final String pos; // 'front' | 'back'
  final String statFocus;
  final List<String> tactics;
  final List<String> thaoLuoc;
  final String gearName;
  final String horseName;

  const TeamUnitSlot({
    required this.generalName,
    this.pos = 'back',
    this.statFocus = 'vo',
    this.tactics = const [],
    this.thaoLuoc = const [],
    this.gearName = '',
    this.horseName = '',
  });

  factory TeamUnitSlot.fromJson(Map<String, dynamic> json) {
    return TeamUnitSlot(
      generalName:
          readString(json, 'generalName', fallback: readString(json, 'name')),
      pos: readString(json, 'pos', fallback: 'back'),
      statFocus: readString(json, 'statFocus',
          fallback: readString(json, 'stat_focus', fallback: 'vo')),
      tactics: readStringList(json, 'tactics'),
      thaoLuoc: readStringList(json, 'thaoLuoc').isNotEmpty
          ? readStringList(json, 'thaoLuoc')
          : readStringList(json, 'thao_luoc'),
      gearName:
          readString(json, 'gearName', fallback: readString(json, 'gear_name')),
      horseName: readString(json, 'horseName',
          fallback: readString(json, 'horse_name')),
    );
  }

  Map<String, dynamic> toJson() => {
        'generalName': generalName,
        'pos': pos,
        'statFocus': statFocus,
        'tactics': tactics,
        'thaoLuoc': thaoLuoc,
        'gearName': gearName,
        'horseName': horseName,
      };

  TeamUnitSlot copyWith({
    String? generalName,
    String? pos,
    String? statFocus,
    List<String>? tactics,
    List<String>? thaoLuoc,
    String? gearName,
    String? horseName,
  }) {
    return TeamUnitSlot(
      generalName: generalName ?? this.generalName,
      pos: pos ?? this.pos,
      statFocus: statFocus ?? this.statFocus,
      tactics: tactics ?? List<String>.from(this.tactics),
      thaoLuoc: thaoLuoc ?? List<String>.from(this.thaoLuoc),
      gearName: gearName ?? this.gearName,
      horseName: horseName ?? this.horseName,
    );
  }
}

class TeamLineup {
  final int? id;
  final int slotIndex;
  final String name;
  final String role;
  final String formation;
  final bool isLocked;
  final String winMatchups;
  final String avoidMatchups;
  final String notes;
  final List<TeamUnitSlot> units;

  const TeamLineup({
    this.id,
    required this.slotIndex,
    required this.name,
    this.role = '',
    this.formation = 'Cánh Cung',
    this.isLocked = false,
    this.winMatchups = '',
    this.avoidMatchups = '',
    this.notes = '',
    required this.units,
  });

  factory TeamLineup.fromJson(Map<String, dynamic> json) {
    final rawUnits = json['units'];
    List<Map<String, dynamic>> unitMaps = const [];
    if (rawUnits is List) {
      unitMaps = readMapList(json, 'units');
    } else if (json['units_json'] is String) {
      try {
        final decoded = jsonDecode(json['units_json'] as String);
        if (decoded is List) {
          unitMaps = [
            for (final item in decoded)
              if (item is Map) Map<String, dynamic>.from(item),
          ];
        }
      } on FormatException {
        unitMaps = const [];
      }
    }
    return TeamLineup(
      id: json['id'] is int ? json['id'] as int : null,
      slotIndex: readInt(json, 'slotIndex',
          fallback: readInt(json, 'slot_index', fallback: 1)),
      name: readString(json, 'name', fallback: 'Đội hình'),
      role: readString(json, 'role'),
      formation: readString(json, 'formation', fallback: 'Cánh Cung'),
      isLocked:
          readBool(json, 'isLocked', fallback: readBool(json, 'is_locked')),
      winMatchups: readString(json, 'winMatchups',
          fallback: readString(json, 'win_matchups')),
      avoidMatchups: readString(json, 'avoidMatchups',
          fallback: readString(json, 'avoid_matchups')),
      notes: readString(json, 'notes'),
      units: [for (final m in unitMaps) TeamUnitSlot.fromJson(m)],
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'slot_index': slotIndex,
        'name': name,
        'role': role,
        'formation': formation,
        'is_locked': isLocked ? 1 : 0,
        'win_matchups': winMatchups,
        'avoid_matchups': avoidMatchups,
        'notes': notes,
        'units_json': jsonEncode([for (final u in units) u.toJson()]),
      };

  Map<String, dynamic> toJson() => {
        'slotIndex': slotIndex,
        'name': name,
        'role': role,
        'formation': formation,
        'isLocked': isLocked,
        'winMatchups': winMatchups,
        'avoidMatchups': avoidMatchups,
        'notes': notes,
        'units': [for (final u in units) u.toJson()],
      };

  TeamLineup copyWith({
    int? id,
    int? slotIndex,
    String? name,
    String? role,
    String? formation,
    bool? isLocked,
    String? winMatchups,
    String? avoidMatchups,
    String? notes,
    List<TeamUnitSlot>? units,
  }) {
    return TeamLineup(
      id: id ?? this.id,
      slotIndex: slotIndex ?? this.slotIndex,
      name: name ?? this.name,
      role: role ?? this.role,
      formation: formation ?? this.formation,
      isLocked: isLocked ?? this.isLocked,
      winMatchups: winMatchups ?? this.winMatchups,
      avoidMatchups: avoidMatchups ?? this.avoidMatchups,
      notes: notes ?? this.notes,
      units: units ?? this.units.map((u) => u.copyWith()).toList(),
    );
  }

  /// Chuyển sang [SimTeamSpec] kèm chỉ số + đặc kỹ thực tế từ kho tướng/đồ/ngựa.
  SimTeamSpec toSimTeamSpec({
    Map<String, General> generalMap = const {},
    Map<String, GearItem> gearMap = const {},
    Map<String, HorseItem> horseMap = const {},
  }) {
    final simUnits = <SimUnitSpec>[];
    for (final u in units) {
      final gen = generalMap[u.generalName];
      final gear = gearMap[u.gearName];
      final horse = horseMap[u.horseName];
      var bVo = 0.0;
      var bTri = 0.0;
      var bThong = 0.0;
      var bCd = 0.0;
      final specials = <String>[];

      void addStat(String statName, double val) {
        final s = statName.toLowerCase();
        if (s.contains('võ') || s == 'vo') {
          bVo += val;
        } else if (s.contains('trí') || s == 'tri') {
          bTri += val;
        } else if (s.contains('thống') || s == 'thong') {
          bThong += val;
        } else if (s.contains('cđ') || s.contains('chủ') || s == 'cd') {
          bCd += val;
        }
      }

      if (gear != null) {
        addStat(gear.stat1Name, gear.stat1Value);
        addStat(gear.stat2Name, gear.stat2Value);
        specials.addAll(gear.specialList);
      }
      if (horse != null) {
        addStat(horse.stat1Name, horse.stat1Value);
        addStat(horse.stat2Name, horse.stat2Value);
        specials.addAll(horse.specialList);
      }

      simUnits.add(
        SimUnitSpec(
          name: u.generalName,
          pos: u.pos,
          statFocus: u.statFocus,
          level: gen?.level ?? 50,
          stars: gen?.stars ?? 0,
          tactics: u.tactics,
          thaoLuoc: u.thaoLuoc,
          specials: specials,
          bonusVo: bVo,
          bonusTri: bTri,
          bonusThong: bThong,
          bonusCd: bCd,
          hasCustomGear: gear != null || horse != null,
        ),
      );
    }

    return SimTeamSpec(
      name: name,
      formation: formation,
      units: simUnits,
    );
  }
}
