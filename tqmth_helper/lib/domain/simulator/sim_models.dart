class SimUnitSpec {
  final String name;
  final String pos; // 'front' | 'back'
  final String
      statFocus; // 'vo' | 'tri' | 'thong' | 'cd' | 'vo_thong' | 'vo_cd'
  final int level;
  final int stars;
  final List<String> tactics;
  final List<String> thaoLuoc;
  final List<String> specials;
  final double bonusVo;
  final double bonusTri;
  final double bonusThong;
  final double bonusCd;
  final bool hasCustomGear;

  const SimUnitSpec({
    required this.name,
    this.pos = 'back',
    this.statFocus = 'vo',
    this.level = 50,
    this.stars = 0,
    this.tactics = const [],
    this.thaoLuoc = const [],
    this.specials = const [],
    this.bonusVo = 0,
    this.bonusTri = 0,
    this.bonusThong = 0,
    this.bonusCd = 0,
    this.hasCustomGear = false,
  });

  SimUnitSpec copyWith({
    String? name,
    String? pos,
    String? statFocus,
    int? level,
    int? stars,
    List<String>? tactics,
    List<String>? thaoLuoc,
    List<String>? specials,
    double? bonusVo,
    double? bonusTri,
    double? bonusThong,
    double? bonusCd,
    bool? hasCustomGear,
  }) {
    return SimUnitSpec(
      name: name ?? this.name,
      pos: pos ?? this.pos,
      statFocus: statFocus ?? this.statFocus,
      level: level ?? this.level,
      stars: stars ?? this.stars,
      tactics: tactics ?? List<String>.from(this.tactics),
      thaoLuoc: thaoLuoc ?? List<String>.from(this.thaoLuoc),
      specials: specials ?? List<String>.from(this.specials),
      bonusVo: bonusVo ?? this.bonusVo,
      bonusTri: bonusTri ?? this.bonusTri,
      bonusThong: bonusThong ?? this.bonusThong,
      bonusCd: bonusCd ?? this.bonusCd,
      hasCustomGear: hasCustomGear ?? this.hasCustomGear,
    );
  }
}

class SimTeamSpec {
  final String name;
  final String formation;
  final double troopsPerUnit;
  final List<SimUnitSpec> units;

  const SimTeamSpec({
    required this.name,
    this.formation = 'Cánh Cung',
    this.troopsPerUnit = 10000,
    required this.units,
  });

  SimTeamSpec copyWith({
    String? name,
    String? formation,
    double? troopsPerUnit,
    List<SimUnitSpec>? units,
  }) {
    return SimTeamSpec(
      name: name ?? this.name,
      formation: formation ?? this.formation,
      troopsPerUnit: troopsPerUnit ?? this.troopsPerUnit,
      units: units ?? this.units.map((u) => u.copyWith()).toList(),
    );
  }
}

class SimMatchupResult {
  final String opponent;
  final double winRate;
  final double drawRate;
  final double lossRate;
  final int avgRemA;
  final int avgRemB;
  final double frontEarlyDeathPct;
  final double avgJiacatProcs;
  final double avgZhouyuProcs;

  const SimMatchupResult({
    required this.opponent,
    required this.winRate,
    required this.drawRate,
    required this.lossRate,
    required this.avgRemA,
    required this.avgRemB,
    required this.frontEarlyDeathPct,
    required this.avgJiacatProcs,
    required this.avgZhouyuProcs,
  });

  List<String> get warnings {
    final list = <String>[];
    if (frontEarlyDeathPct >= 30.0) {
      list.add('Tank vỡ sớm ≤H3 (${frontEarlyDeathPct.toStringAsFixed(1)}%)');
    }
    if (avgJiacatProcs >= 8.0) {
      list.add('Mồi Gia Cát ${avgJiacatProcs.toStringAsFixed(1)} lần');
    }
    if (avgZhouyuProcs >= 8.0) {
      list.add('Mồi Chu Du ${avgZhouyuProcs.toStringAsFixed(1)} lần');
    }
    return list;
  }
}

class GauntletResult {
  final int streakLen;
  final double avgStreak;
  final double fullSweepPct;
  final int avgEnemyKilled;

  const GauntletResult({
    required this.streakLen,
    required this.avgStreak,
    required this.fullSweepPct,
    required this.avgEnemyKilled,
  });
}

class GridSearchEntry {
  final String label;
  final String tacticName;
  final double avgWinRate;
  final List<double> matchupWinRates;

  const GridSearchEntry({
    required this.label,
    required this.tacticName,
    required this.avgWinRate,
    required this.matchupWinRates,
  });
}

class TeamSimulationReport {
  final String teamName;
  final String mode;
  final int runs;
  final double avgWinRate;
  final List<SimMatchupResult> matchups;
  final GauntletResult? gauntlet;

  const TeamSimulationReport({
    required this.teamName,
    required this.mode,
    required this.runs,
    required this.avgWinRate,
    required this.matchups,
    this.gauntlet,
  });
}
