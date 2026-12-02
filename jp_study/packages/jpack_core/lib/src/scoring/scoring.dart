/// Chấm điểm JLPT xấp xỉ theo §2.4 (JLPT thật dùng điểm quy đổi IRT, đây chỉ là ước lượng).
library;

/// Một câu hỏi đã chấm: thuộc nhóm điểm nào, bao nhiêu `points`, có đúng không (bỏ trống = sai).
class ScoredItem {
  const ScoredItem({required this.scoreGroup, required this.points, required this.correct});

  final String scoreGroup;
  final int points;
  final bool correct;
}

class GroupSpec {
  const GroupSpec({required this.id, required this.title, required this.max, required this.cutoff});

  final String id, title;
  final int max, cutoff;
}

class GroupResult {
  const GroupResult({required this.spec, required this.score, required this.earnedPoints, required this.totalPoints});

  final GroupSpec spec;

  /// Điểm đã quy đổi về thang `spec.max`.
  final int score;
  final int earnedPoints, totalPoints;

  /// Bị liệt: điểm nhóm thấp hơn điểm liệt.
  bool get belowCutoff => score < spec.cutoff;
}

class ExamResult {
  const ExamResult({
    required this.groups,
    required this.total,
    required this.passTotal,
    required this.passed,
    required this.failedGroups,
  });

  final List<GroupResult> groups;
  final int total, passTotal;
  final bool passed;

  /// Các nhóm bị liệt (điểm < điểm liệt).
  final List<GroupSpec> failedGroups;

  bool get belowPassTotal => total < passTotal;

  Map<String, int> get groupScores => {for (final g in groups) g.spec.id: g.score};

  /// Thông báo tiếng Việt cho màn hình kết quả, vd `Liệt phần Nghe hiểu`.
  List<String> get failureReasons => [
        for (final g in failedGroups) 'Liệt phần ${g.title} (${_score(groups, g)}/${g.max}, điểm liệt ${g.cutoff})',
        if (belowPassTotal) 'Tổng điểm $total chưa đạt mức đỗ $passTotal',
      ];

  static int _score(List<GroupResult> gs, GroupSpec g) => gs.firstWhere((x) => x.spec.id == g.id).score;
}

/// `group_score = round(group_max × Σ points câu đúng / Σ points của nhóm)`; `total = Σ group_score`.
/// Đỗ ⇔ `total ≥ passTotal` và mọi `group_score ≥ cutoff`.
/// Câu có `scoreGroup` không nằm trong [groups] bị bỏ qua (validator đã chặn từ trước).
ExamResult scoreExam({
  required int passTotal,
  required List<GroupSpec> groups,
  required Iterable<ScoredItem> items,
}) {
  final list = items.toList();
  final results = <GroupResult>[];
  for (final g in groups) {
    var earned = 0, total = 0;
    for (final it in list.where((e) => e.scoreGroup == g.id)) {
      total += it.points;
      if (it.correct) earned += it.points;
    }
    final score = total == 0 ? 0 : (g.max * earned / total).round();
    results.add(GroupResult(spec: g, score: score, earnedPoints: earned, totalPoints: total));
  }
  final sum = results.fold<int>(0, (a, r) => a + r.score);
  final failed = [for (final r in results) if (r.belowCutoff) r.spec];
  return ExamResult(
    groups: results,
    total: sum,
    passTotal: passTotal,
    passed: sum >= passTotal && failed.isEmpty,
    failedGroups: failed,
  );
}
