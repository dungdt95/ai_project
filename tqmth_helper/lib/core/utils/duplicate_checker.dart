/// Loại tài nguyên bị trùng lặp giữa các đội hình.
enum DuplicateType { general, tactic, gear, horse }

class DuplicateIssue {
  final DuplicateType type;
  final String itemName;
  final List<String> locations;

  const DuplicateIssue({
    required this.type,
    required this.itemName,
    required this.locations,
  });

  String get typeLabel {
    switch (type) {
      case DuplicateType.general:
        return 'Tướng';
      case DuplicateType.tactic:
        return 'Chiến pháp';
      case DuplicateType.gear:
        return 'Trang bị';
      case DuplicateType.horse:
        return 'Ngựa';
    }
  }

  String get message =>
      '$typeLabel "$itemName" bị trùng ở: ${locations.join(', ')}';
}

class TeamUnitRef {
  final String generalName;
  final List<String> tactics;
  final String gearName;
  final String horseName;

  const TeamUnitRef({
    required this.generalName,
    required this.tactics,
    this.gearName = '',
    this.horseName = '',
  });
}

class TeamRef {
  final String teamName;
  final List<TeamUnitRef> units;

  const TeamRef({required this.teamName, required this.units});
}

/// Kiểm tra trùng lặp Tướng, Chiến pháp, Trang bị, Ngựa trên toàn bộ danh sách đội.
List<DuplicateIssue> findDuplicateIssues(List<TeamRef> teams) {
  final generalMap = <String, List<String>>{};
  final tacticMap = <String, List<String>>{};
  final gearMap = <String, List<String>>{};
  final horseMap = <String, List<String>>{};

  void record(Map<String, List<String>> map, String rawKey, String loc) {
    final key = rawKey.trim();
    if (key.isEmpty || key == '—' || key == '-') return;
    map.putIfAbsent(key, () => []).add(loc);
  }

  for (final team in teams) {
    for (final unit in team.units) {
      final loc = '${team.teamName} (${unit.generalName})';
      record(generalMap, unit.generalName, team.teamName);
      for (final tactic in unit.tactics) {
        record(tacticMap, tactic, loc);
      }
      record(gearMap, unit.gearName, loc);
      record(horseMap, unit.horseName, loc);
    }
  }

  final issues = <DuplicateIssue>[];
  void collect(DuplicateType type, Map<String, List<String>> map) {
    for (final entry in map.entries) {
      if (entry.value.length > 1) {
        issues.add(
          DuplicateIssue(
            type: type,
            itemName: entry.key,
            locations: List.unmodifiable(entry.value),
          ),
        );
      }
    }
  }

  collect(DuplicateType.general, generalMap);
  collect(DuplicateType.tactic, tacticMap);
  collect(DuplicateType.gear, gearMap);
  collect(DuplicateType.horse, horseMap);
  return issues;
}
