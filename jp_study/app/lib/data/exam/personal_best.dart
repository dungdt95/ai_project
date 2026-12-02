import 'dart:convert';

import 'package:jpack_core/jpack_core.dart' show ScoreGroup;

import '../progress_db/progress_database.dart' show ExamAttemptRow;

/// Ảnh chụp tối thiểu của một lượt thi để so sánh (tách khỏi Drift để logic thuần test được).
class AttemptSnapshot {
  const AttemptSnapshot({
    required this.id,
    required this.examUid,
    required this.takenAt,
    required this.totalScore,
    required this.durationSec,
    required this.groupScores,
  });

  factory AttemptSnapshot.fromRow(ExamAttemptRow r) => AttemptSnapshot(
    id: r.id,
    examUid: r.examUid,
    takenAt: r.takenAt,
    totalScore: r.totalScore,
    durationSec: r.durationSec,
    groupScores: _groupScores(r.groupScoresJson),
  );

  final int id, takenAt, totalScore, durationSec;
  final String examUid;

  /// Điểm từng nhóm (`group_id -> điểm`).
  final Map<String, int> groupScores;

  static Map<String, int> _groupScores(String json) {
    try {
      final v = jsonDecode(json);
      return v is Map
          ? {
              for (final e in v.entries)
                if (e.key is String && e.value is num) e.key as String: (e.value as num).round(),
            }
          : const {};
    } on FormatException {
      return const {};
    }
  }
}

/// Chênh lệch của một nhóm điểm giữa hai lượt, theo % của điểm tối đa nhóm. [previousPercent] null nếu lượt trước
/// không có nhóm này.
class GroupDelta {
  const GroupDelta({required this.groupId, required this.title, required this.currentPercent, this.previousPercent});

  final String groupId, title;
  final int currentPercent;
  final int? previousPercent;

  int? get delta => previousPercent == null ? null : currentPercent - previousPercent!;
}

/// So sánh lượt hiện tại với lượt gần nhất TRƯỚC nó cùng đề (M9.6).
class PersonalBest {
  const PersonalBest({
    required this.previousTotal,
    required this.currentTotal,
    required this.previousDurationSec,
    required this.currentDurationSec,
    required this.groups,
  });

  final int previousTotal, currentTotal, previousDurationSec, currentDurationSec;
  final List<GroupDelta> groups;

  int get totalDelta => currentTotal - previousTotal;

  /// Dương = lâu hơn lượt trước.
  int get durationDeltaSec => currentDurationSec - previousDurationSec;
}

/// Lượt gần nhất trước [current] cùng `exam_uid` (xếp theo `takenAt` rồi `id`); `null` nếu đây là lượt đầu.
AttemptSnapshot? previousAttempt(AttemptSnapshot current, Iterable<AttemptSnapshot> all) {
  AttemptSnapshot? best;
  for (final a in all) {
    if (a.examUid != current.examUid || a.id == current.id) continue;
    final before = a.takenAt < current.takenAt || (a.takenAt == current.takenAt && a.id < current.id);
    if (!before) continue;
    if (best == null || a.takenAt > best.takenAt || (a.takenAt == best.takenAt && a.id > best.id)) best = a;
  }
  return best;
}

int _percent(int score, int max) => max <= 0 ? 0 : (score * 100 / max).round();

/// Tính so sánh; `null` khi không có lượt trước. [groups] là các nhóm điểm của đề (cho tên + điểm tối đa).
PersonalBest? comparePersonalBest(AttemptSnapshot current, Iterable<AttemptSnapshot> all, List<ScoreGroup> groups) {
  final prev = previousAttempt(current, all);
  if (prev == null) return null;
  return PersonalBest(
    previousTotal: prev.totalScore,
    currentTotal: current.totalScore,
    previousDurationSec: prev.durationSec,
    currentDurationSec: current.durationSec,
    groups: [
      for (final g in groups)
        GroupDelta(
          groupId: g.id,
          title: g.title,
          currentPercent: _percent(current.groupScores[g.id] ?? 0, g.max),
          previousPercent: prev.groupScores.containsKey(g.id) ? _percent(prev.groupScores[g.id]!, g.max) : null,
        ),
    ],
  );
}
