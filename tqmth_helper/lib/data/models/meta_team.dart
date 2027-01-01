import 'dart:convert';
import '../../core/utils/json_helpers.dart';
import '../../domain/simulator/sim_models.dart';
import 'team_lineup.dart';

class MetaTeam {
  final int? id;
  final String name;
  final String category; // 'PVP' | 'NPC'
  final String formation;
  final int troopsPerUnit;
  final List<TeamUnitSlot> units;

  const MetaTeam({
    this.id,
    required this.name,
    this.category = 'PVP',
    this.formation = 'Cánh Cung',
    this.troopsPerUnit = 10000,
    required this.units,
  });

  factory MetaTeam.fromJson(Map<String, dynamic> json) {
    final name = readString(json, 'name').trim();
    if (name.isEmpty) {
      throw const FormatException('Thiếu tên đội Meta.');
    }
    List<Map<String, dynamic>> unitMaps = const [];
    if (json['units'] is List) {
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
    return MetaTeam(
      id: json['id'] is int ? json['id'] as int : null,
      name: name,
      category: readString(json, 'category', fallback: 'PVP'),
      formation: readString(json, 'formation', fallback: 'Cánh Cung'),
      troopsPerUnit: readInt(json, 'troopsPerUnit',
          fallback: readInt(json, 'troops_per_unit', fallback: 10000)),
      units: [for (final m in unitMaps) TeamUnitSlot.fromJson(m)],
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'category': category,
        'formation': formation,
        'troops_per_unit': troopsPerUnit,
        'units_json': jsonEncode([for (final u in units) u.toJson()]),
      };

  Map<String, dynamic> toJson() => {
        'name': name,
        'category': category,
        'formation': formation,
        'troopsPerUnit': troopsPerUnit,
        'units': [for (final u in units) u.toJson()],
      };

  SimTeamSpec toSimTeamSpec() => SimTeamSpec(
        name: name,
        formation: formation,
        troopsPerUnit: troopsPerUnit.toDouble(),
        units: [
          for (final u in units)
            SimUnitSpec(
              name: u.generalName,
              pos: u.pos,
              statFocus: u.statFocus,
              tactics: u.tactics,
              thaoLuoc: u.thaoLuoc,
            ),
        ],
      );
}
