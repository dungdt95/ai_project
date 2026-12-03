// Lộ trình học (PLAN_PHASE3 §2.2). Thuần Dart, không import Flutter.

class SkillSection {
  const SkillSection({
    required this.heading,
    this.body,
    this.bullets = const [],
  });

  final String heading;
  final String? body;
  final List<String> bullets;
}

class SkillLevel {
  const SkillLevel({
    required this.id,
    required this.order,
    required this.title,
    required this.description,
  });

  final String id;
  final int order;
  final String title;
  final String description;
}

class Skill {
  const Skill({
    required this.id,
    required this.levelId,
    required this.order,
    required this.title,
    required this.summary,
    required this.estimatedMinutes,
    required this.sections,
    required this.keyPoints,
    required this.practiceRecipeIds,
    required this.relatedTipIds,
  });

  final String id;
  final String levelId;
  final int order;
  final String title;
  final String summary;
  final int estimatedMinutes;
  final List<SkillSection> sections;
  final List<String> keyPoints;

  /// Nấu xong một trong các món này là hoàn thành kỹ năng. Rỗng = học lý thuyết.
  final List<String> practiceRecipeIds;
  final List<String> relatedTipIds;

  bool get isTheoryOnly => practiceRecipeIds.isEmpty;
}

/// Tiến độ của một kỹ năng đã hoàn thành.
enum SkillMethod { cooked, manual }

extension SkillMethodX on SkillMethod {
  String get code => name;

  static SkillMethod? parse(Object? v) {
    if (v is! String) return null;
    for (final m in SkillMethod.values) {
      if (m.code == v) return m;
    }
    return null;
  }
}

class SkillProgress {
  const SkillProgress({
    required this.skillId,
    required this.completedAtMs,
    required this.method,
  });

  final String skillId;
  final int completedAtMs;
  final SkillMethod method;

  Map<String, Object?> toRow() => {
    'skill_id': skillId,
    'completed_at_ms': completedAtMs,
    'method': method.code,
  };

  static SkillProgress? fromRow(Map<String, Object?> row) {
    final id = row['skill_id'];
    final at = row['completed_at_ms'];
    final method = SkillMethodX.parse(row['method']);
    if (id is! String || id.isEmpty || at is! int || method == null) {
      return null;
    }
    return SkillProgress(skillId: id, completedAtMs: at, method: method);
  }

  Map<String, Object?> toJson() => {
    'skillId': skillId,
    'completedAtMs': completedAtMs,
    'method': method.code,
  };

  static SkillProgress? fromJson(Object? json) {
    if (json is! Map) return null;
    return fromRow({
      'skill_id': json['skillId'],
      'completed_at_ms': json['completedAtMs'],
      'method': json['method'],
    });
  }
}

/// Số kỹ năng đã xong / tổng của một cấp.
class LevelProgress {
  const LevelProgress(this.done, this.total);

  final int done;
  final int total;

  bool get isComplete => total > 0 && done == total;
  double get fraction => total == 0 ? 0 : done / total;
  int get percent => (fraction * 100).round();
}

class SkillContent {
  const SkillContent({
    required this.contentVersion,
    required this.levels,
    required this.skills,
  });

  final int contentVersion;

  /// Đã sắp theo `order`.
  final List<SkillLevel> levels;

  /// Đã sắp theo (cấp, `order`) — thứ tự học đề xuất.
  final List<Skill> skills;

  Skill? skillById(String id) {
    for (final s in skills) {
      if (s.id == id) return s;
    }
    return null;
  }

  SkillLevel? levelById(String id) {
    for (final l in levels) {
      if (l.id == id) return l;
    }
    return null;
  }

  List<Skill> skillsOfLevel(String levelId) => [
    for (final s in skills)
      if (s.levelId == levelId) s,
  ];

  LevelProgress levelProgress(String levelId, Set<String> completed) {
    final list = skillsOfLevel(levelId);
    return LevelProgress(
      list.where((s) => completed.contains(s.id)).length,
      list.length,
    );
  }

  /// Bài học tiếp theo = kỹ năng chưa xong đầu tiên theo thứ tự đề xuất (khoá mềm:
  /// chỉ gợi ý, không chặn). null khi đã xong hết.
  Skill? nextSkill(Set<String> completed) {
    for (final s in skills) {
      if (!completed.contains(s.id)) return s;
    }
    return null;
  }

  /// Các kỹ năng liên kết tới mẹo [tipId] (mục "Kỹ năng liên quan" ở chi tiết mẹo).
  List<Skill> skillsForTip(String tipId) => [
    for (final s in skills)
      if (s.relatedTipIds.contains(tipId)) s,
  ];

  /// Các kỹ năng có món thực hành là [recipeId].
  List<Skill> skillsForRecipe(String recipeId) => [
    for (final s in skills)
      if (s.practiceRecipeIds.contains(recipeId)) s,
  ];
}
