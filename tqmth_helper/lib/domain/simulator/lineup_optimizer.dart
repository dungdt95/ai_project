import '../../core/utils/duplicate_checker.dart';
import 'combat_engine.dart';
import 'sim_models.dart';

enum OptimizeMode { pvp, npc, hybrid }

class OptimizerGeneralInput {
  final String name;
  final String faction;
  final String troopType;
  final int level;
  final int stars;
  final String role;
  final String statFocus;

  const OptimizerGeneralInput({
    required this.name,
    required this.faction,
    required this.troopType,
    this.level = 50,
    this.stars = 0,
    this.role = '',
    this.statFocus = 'vo',
  });
}

class SuggestedTeamResult {
  final SimTeamSpec team;
  final String roleLabel;
  final bool isLocked;
  final double avgWinRate;
  final String simMode;

  const SuggestedTeamResult({
    required this.team,
    required this.roleLabel,
    required this.isLocked,
    required this.avgWinRate,
    required this.simMode,
  });
}

class OptimizationOutput {
  final List<SuggestedTeamResult> teams;
  final List<DuplicateIssue> duplicateIssues;
  final String summary;

  const OptimizationOutput({
    required this.teams,
    required this.duplicateIssues,
    required this.summary,
  });
}

class _CoreTemplate {
  final String title;
  final String roleLabel;
  final String formation;
  final String simMode;
  final List<String> generals;
  final List<String> positions;
  final List<String> focuses;
  final List<List<String>> preferredTactics;

  const _CoreTemplate({
    required this.title,
    required this.roleLabel,
    required this.formation,
    required this.simMode,
    required this.generals,
    required this.positions,
    required this.focuses,
    required this.preferredTactics,
  });
}

const List<_CoreTemplate> _pvpTemplates = [
  _CoreTemplate(
    title: 'Đào Viên Bùng Nổ (3/3 Thục)',
    roleLabel: 'PVP Chủ lực S+',
    formation: 'Cánh Cung',
    simMode: 'PVP',
    generals: ['Lưu Bị', 'Trương Phi', 'Quan Vũ'],
    positions: ['front', 'back', 'back'],
    focuses: ['tri', 'vo_cd', 'vo'],
    preferredTactics: [
      [
        'Mặc Giáp Cầm Binh',
        'Né Tránh Nhuệ Khí',
        'Đúc Giáp Hạ Khiên',
        'Thanh Nang Cấp Cứu'
      ],
      [
        'Uy Danh Hiển Hách',
        'Trảm Tướng Đoạt Cờ',
        'Phá Quân Đánh Địch',
        'Tập Kích Thần Tốc'
      ],
      [
        'Phá Trận Giải Vây',
        'Nước Dìm Bảy Quân',
        'Thần Linh Giúp Sức',
        'Nghênh Địch'
      ],
    ],
  ),
  _CoreTemplate(
    title: 'Ngô Đồng Thủ Phản Công (3/3 Ngô)',
    roleLabel: 'PVP Chủ lực S+',
    formation: 'Cánh Cung',
    simMode: 'PVP',
    generals: ['Từ Thịnh', 'Đại Kiều', 'Tôn Sách'],
    positions: ['front', 'back', 'back'],
    focuses: ['thong', 'tri', 'vo'],
    preferredTactics: [
      [
        'Hết Lòng Tương Trợ',
        'Đúc Giáp Hạ Khiên',
        'Né Tránh Nhuệ Khí',
        'Vườn Không Nhà Trống'
      ],
      [
        'Thanh Nang Cấp Cứu',
        'Cuồng Phong Nổi Lên',
        'Phá Đê Diệt Địch',
        'Bày Mưu Tính Kế'
      ],
      [
        'Phá Quân Đánh Địch',
        'Dũng Quán Tam Quân',
        'Uy Danh Hiển Hách',
        'Trảm Tướng Đoạt Cờ'
      ],
    ],
  ),
  _CoreTemplate(
    title: 'Thục Hoàng Trung Vuông Tròn (3/3 Thục)',
    roleLabel: 'PVP / Liên chiến',
    formation: 'Vuông Tròn',
    simMode: 'PVP',
    generals: ['Lưu Bị', 'Trương Phi', 'Hoàng Trung'],
    positions: ['front', 'front', 'back'],
    focuses: ['tri', 'vo', 'vo'],
    preferredTactics: [
      ['Mặc Giáp Cầm Binh', 'Né Tránh Nhuệ Khí', 'Chí Lớn Vượt Khó'],
      ['Uy Danh Hiển Hách', 'Trảm Tướng Đoạt Cờ', 'Nước Dìm Bảy Quân'],
      ['Dáng Vẻ Dũng Mãnh', 'Dũng Quán Tam Quân', 'Binh Quý Thần Tốc'],
    ],
  ),
];

const List<_CoreTemplate> _npcTemplates = [
  _CoreTemplate(
    title: 'Lã Bố Vuông Tròn (3/3 Quần)',
    roleLabel: 'NPC / Công thành',
    formation: 'Vuông Tròn',
    simMode: 'NPC',
    generals: ['Thái Văn Cơ', 'Hoa Đà', 'Lã Bố'],
    positions: ['front', 'front', 'back'],
    focuses: ['tri', 'tri', 'vo'],
    preferredTactics: [
      ['Chí Lớn Vượt Khó', 'Uống Rượu Ca Hát', 'Đúc Giáp Hạ Khiên'],
      ['Thu Quân Nghỉ Ngơi', 'Bày Mưu Tính Kế', 'Thanh Nang Cấp Cứu'],
      [
        'Binh Quý Thần Tốc',
        'Quét Sạch Quân Thù',
        'Tập Kích Đêm',
        'Dáng Vẻ Dũng Mãnh'
      ],
    ],
  ),
  _CoreTemplate(
    title: 'Ngụy Phản Kích Ly Gián (3/3 Ngụy)',
    roleLabel: 'Thủ thành / Hỗ trợ',
    formation: 'Cánh Cung',
    simMode: 'NPC',
    generals: ['Điển Vi', 'Đặng Ngải', 'Hạ Hầu Uyển'],
    positions: ['front', 'back', 'back'],
    focuses: ['vo_thong', 'tri', 'cd'],
    preferredTactics: [
      ['Lâm Nguy Dũng Mãnh', 'Chiến Dưỡng Chiến', 'Như Tắm Gió Xuân'],
      ['Dùng Mưu Ly Gián', 'Bó Tay Bất Lực', 'Văn Trị Võ Công'],
      ['Lâm Trận Đột Kích', 'Tập Kích Đêm', 'Cường Tập', 'Bắn Kích Viên Môn'],
    ],
  ),
  _CoreTemplate(
    title: 'Ngô Song Sát Mượn Gió (3/3 Ngô)',
    roleLabel: 'Hỗ trợ / NPC',
    formation: 'Cánh Cung',
    simMode: 'NPC',
    generals: ['Tôn Kiên', 'Lã Mông', 'Thái Sử Từ'],
    positions: ['front', 'back', 'back'],
    focuses: ['thong', 'tri', 'vo'],
    preferredTactics: [
      [
        'Hỏa Vũ',
        'Như Tắm Gió Xuân',
        'Vườn Không Nhà Trống',
        'Dựng Cờ Khởi Nghĩa'
      ],
      [
        'Mượn Gió Bẻ Măng',
        'Hiền Tài Phò Tá',
        'Phá Đê Diệt Địch',
        'Nói Cười Diệt Địch'
      ],
      ['Bắn Kích Viên Môn', 'Cường Tập', 'Tập Kích Đêm', 'Dáng Vẻ Dũng Mãnh'],
    ],
  ),
];

/// Bộ đề xuất đội hình Offline 100% Pure Dart:
/// - Giữ nguyên các đội đã LOCK
/// - Loại bỏ toàn bộ tướng nằm trong BAN
/// - Đảm bảo 0 trùng lặp tướng và chiến pháp
/// - Chấm điểm thực tế bằng [simulateAgainstBenchmarks].
OptimizationOutput optimizeLineups({
  required List<OptimizerGeneralInput> ownedGenerals,
  required List<String> ownedTactics,
  required OptimizeMode mode,
  Set<String> bannedGenerals = const {},
  List<SimTeamSpec> lockedTeams = const [],
  List<SimTeamSpec> pvpBenchmarks = const [],
  List<SimTeamSpec> npcBenchmarks = const [],
  int maxTeams = 5,
  int simRuns = 60,
  int seed = 42,
}) {
  final usedGenerals = <String>{...bannedGenerals};
  final usedTactics = <String>{};
  final results = <SuggestedTeamResult>[];

  final pvpOpps =
      pvpBenchmarks.isNotEmpty ? pvpBenchmarks : kDefaultPvpBenchmarks;
  final npcOpps =
      npcBenchmarks.isNotEmpty ? npcBenchmarks : kDefaultNpcBenchmarks;

  // 1. Giữ nguyên đội LOCK
  for (final locked in lockedTeams) {
    for (final u in locked.units) {
      usedGenerals.add(u.name);
      for (final t in u.tactics) {
        if (t.trim().isNotEmpty) usedTactics.add(t.trim());
      }
    }
    final modeStr = mode == OptimizeMode.npc ? 'NPC' : 'PVP';
    final report = simulateAgainstBenchmarks(
      locked,
      modeStr == 'NPC' ? npcOpps : pvpOpps,
      runs: simRuns,
      seed: seed + results.length * 100,
      mode: modeStr,
    );
    results.add(
      SuggestedTeamResult(
        team: locked,
        roleLabel: 'Đã LOCK',
        isLocked: true,
        avgWinRate: report.avgWinRate,
        simMode: modeStr,
      ),
    );
  }

  final generalByName = {for (final g in ownedGenerals) g.name: g};
  final availableTactics =
      ownedTactics.where((t) => !usedTactics.contains(t)).toList();

  List<String> pickTactics(List<String> preferred, int count) {
    final chosen = <String>[];
    for (final p in preferred) {
      if (chosen.length >= count) break;
      if (availableTactics.contains(p) && !usedTactics.contains(p)) {
        chosen.add(p);
        usedTactics.add(p);
        availableTactics.remove(p);
      }
    }
    while (chosen.length < count && availableTactics.isNotEmpty) {
      final fallback = availableTactics.removeAt(0);
      chosen.add(fallback);
      usedTactics.add(fallback);
    }
    return chosen;
  }

  final orderedTemplates = switch (mode) {
    OptimizeMode.pvp => [..._pvpTemplates, ..._npcTemplates],
    OptimizeMode.npc => [..._npcTemplates, ..._pvpTemplates],
    OptimizeMode.hybrid => [
        _pvpTemplates[0],
        _pvpTemplates[1],
        ..._npcTemplates,
        _pvpTemplates[2]
      ],
  };

  // 2. Xếp theo khung chuẩn 3/3 cùng phe nếu đủ tướng chưa dùng và chưa BAN
  for (final tpl in orderedTemplates) {
    if (results.length >= maxTeams) break;
    final canBuild = tpl.generals.every(
      (name) => generalByName.containsKey(name) && !usedGenerals.contains(name),
    );
    if (!canBuild) continue;

    final units = <SimUnitSpec>[];
    for (var i = 0; i < 3; i++) {
      final g = generalByName[tpl.generals[i]]!;
      usedGenerals.add(g.name);
      final tactics = pickTactics(tpl.preferredTactics[i], 2);
      units.add(
        SimUnitSpec(
          name: g.name,
          pos: tpl.positions[i],
          statFocus: tpl.focuses[i],
          level: g.level,
          stars: g.stars,
          tactics: tactics,
        ),
      );
    }

    final simMode = mode == OptimizeMode.npc
        ? 'NPC'
        : (mode == OptimizeMode.pvp ? 'PVP' : tpl.simMode);
    final teamSpec = SimTeamSpec(
      name: 'Đội ${results.length + 1} — ${tpl.title}',
      formation: tpl.formation,
      units: units,
    );
    final report = simulateAgainstBenchmarks(
      teamSpec,
      simMode == 'NPC' ? npcOpps : pvpOpps,
      runs: simRuns,
      seed: seed + results.length * 100,
      mode: simMode,
    );
    results.add(
      SuggestedTeamResult(
        team: teamSpec,
        roleLabel: tpl.roleLabel,
        isLocked: false,
        avgWinRate: report.avgWinRate,
        simMode: simMode,
      ),
    );
  }

  // 3. Nếu vẫn còn slot, gom các tướng còn lại theo cùng phe ưu tiên cấp cao
  final remaining = ownedGenerals
      .where((g) => !usedGenerals.contains(g.name))
      .toList()
    ..sort((a, b) => b.level.compareTo(a.level));

  while (results.length < maxTeams && remaining.length >= 3) {
    List<OptimizerGeneralInput>? trio;
    for (final fac in ['Thục', 'Ngô', 'Ngụy', 'Quần']) {
      final sameFac = remaining.where((g) => g.faction == fac).toList();
      if (sameFac.length >= 3) {
        trio = sameFac.take(3).toList();
        break;
      }
    }
    trio ??= remaining.take(3).toList();
    for (final g in trio) {
      remaining.remove(g);
      usedGenerals.add(g.name);
    }

    // Chọn 1 Tank đứng Hàng Trước (ưu tiên có chữ Trước/Phòng Thủ/Trị Liệu)
    trio.sort((a, b) {
      final aFront =
          a.role.contains('Trước') || a.role.contains('Phòng Thủ') ? 0 : 1;
      final bFront =
          b.role.contains('Trước') || b.role.contains('Phòng Thủ') ? 0 : 1;
      return aFront.compareTo(bFront);
    });

    final units = <SimUnitSpec>[];
    for (var i = 0; i < 3; i++) {
      final g = trio[i];
      units.add(
        SimUnitSpec(
          name: g.name,
          pos: i == 0 ? 'front' : 'back',
          statFocus: g.statFocus,
          level: g.level,
          stars: g.stars,
          tactics: pickTactics(const [], 2),
        ),
      );
    }
    final isSameFac = trio.map((e) => e.faction).toSet().length == 1;
    final label = isSameFac ? 'Đội ${trio.first.faction} (3/3)' : 'Đội Hỗn Hợp';
    final simMode = mode == OptimizeMode.pvp ? 'PVP' : 'NPC';
    final teamSpec = SimTeamSpec(
      name: 'Đội ${results.length + 1} — $label',
      formation: 'Cánh Cung',
      units: units,
    );
    final report = simulateAgainstBenchmarks(
      teamSpec,
      simMode == 'NPC' ? npcOpps : pvpOpps,
      runs: simRuns,
      seed: seed + results.length * 100,
      mode: simMode,
    );
    results.add(
      SuggestedTeamResult(
        team: teamSpec,
        roleLabel: isSameFac ? 'Hỗ trợ 3/3 phe' : 'Đội dự bị',
        isLocked: false,
        avgWinRate: report.avgWinRate,
        simMode: simMode,
      ),
    );
  }

  final refs = [
    for (final r in results)
      TeamRef(
        teamName: r.team.name,
        units: [
          for (final u in r.team.units)
            TeamUnitRef(generalName: u.name, tactics: u.tactics),
        ],
      ),
  ];
  final duplicates = findDuplicateIssues(refs);
  final summary =
      'Đã xếp ${results.length} đội (${lockedTeams.length} đội LOCK, ${bannedGenerals.length} tướng BAN) · Trùng lặp: ${duplicates.length}.';

  return OptimizationOutput(
    teams: results,
    duplicateIssues: duplicates,
    summary: summary,
  );
}
