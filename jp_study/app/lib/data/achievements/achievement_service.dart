import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:jpack_core/jpack_core.dart' show ScoreGroup;

import '../../core/clock.dart';
import '../exam/exam_data.dart';
import '../games/activity_repository.dart';
import '../games/boss.dart';
import '../games/kanji_wall.dart';
import '../habit/habit_service.dart';
import '../progress_db/progress_database.dart';
import '../srs/srs_scheduler.dart';
import 'achievement_defs.dart';

/// Nguồn số liệu cho huy hiệu. Tách interface để test dùng số liệu dựng sẵn.
abstract interface class AchievementStatsSource {
  Future<AchievementStats> load();
}

/// Một huy hiệu kèm tiến độ và thời điểm mở khoá (`null` = chưa mở).
class AchievementStatus {
  const AchievementStatus({required this.def, required this.progress, this.unlockedAt});

  final AchievementDef def;
  final AchievementProgress progress;
  final int? unlockedAt;

  bool get isUnlocked => unlockedAt != null;
}

/// Tỷ lệ % (0–100, làm tròn xuống) điểm nhóm Nghe của một lượt thi; `null` nếu không có nhóm Nghe hoặc max ≤ 0.
int? listeningPercent(Map<String, Object?> groupScores, List<ScoreGroup> groups) {
  for (final g in groups) {
    final isListening = g.id.toLowerCase().contains('listening') || g.title.toLowerCase().contains('nghe');
    final score = groupScores[g.id];
    if (!isListening || g.max <= 0 || score is! num) continue;
    return (score * 100 ~/ g.max).clamp(0, 100);
  }
  return null;
}

/// Đọc số liệu thật từ `progress.db` + các repository đã có. Chỉ ĐỌC (không đụng `srs_cards` — §8.1).
class DbAchievementStatsSource implements AchievementStatsSource {
  DbAchievementStatsSource({
    required this.progress,
    required this.habit,
    required this.activity,
    required this.kanjiSummaries,
    required this.examGroups,
  });

  final ProgressDatabase progress;
  final HabitService habit;
  final ActivityRepository activity;

  /// Tóm tắt Bức tường Kanji theo gói (gói đang bật).
  final Future<Iterable<KanjiWallSummary>> Function() kanjiSummaries;

  /// Nhóm điểm của các đề (`exam_uid -> nhóm`); đề không còn thì vắng mặt.
  final Future<Map<String, List<ScoreGroup>>> Function() examGroups;

  @override
  Future<AchievementStats> load() async {
    final snap = await habit.snapshot();
    final cards = progress.srsCards;
    final longCnt = cards.itemUid.count();
    final longQ = progress.selectOnly(cards)
      ..addColumns([longCnt])
      ..where(cards.state.equals(SrsStates.review) & cards.stability.isBiggerThanValue(masteredStabilityDays));
    final longTerm = (await longQ.getSingle()).read(longCnt) ?? 0;

    var kanjiRemembered = 0, kanjiTotal = 0;
    var bestFraction = -1.0;
    for (final s in await kanjiSummaries()) {
      if (s.total == 0) continue;
      final f = s.remembered / s.total;
      if (f > bestFraction) {
        bestFraction = f;
        kanjiRemembered = s.remembered;
        kanjiTotal = s.total;
      }
    }

    final attempts = await progress.select(progress.examAttempts).get();
    final strictPasses = attempts.where((a) => a.mode == ExamMode.strict.dbValue && a.isPassed).length;
    final groups = attempts.isEmpty ? const <String, List<ScoreGroup>>{} : await examGroups();
    var listeningBest = 0;
    for (final a in attempts) {
      final g = groups[a.examUid];
      final scores = _decodeMap(a.groupScoresJson);
      final pct = g == null ? null : listeningPercent(scores, g);
      if (pct != null && pct > listeningBest) listeningBest = pct;
    }

    final conquered = {
      for (final r in await activity.records(ActivityKind.boss))
        if (bossPassed(r.score, r.maxScore)) r.scopeKey,
    };

    return AchievementStats(
      goalStreakDays: snap.longestStreak > snap.currentStreak ? snap.longestStreak : snap.currentStreak,
      longTermCards: longTerm,
      kanjiRemembered: kanjiRemembered,
      kanjiTotal: kanjiTotal,
      strictPasses: strictPasses,
      listeningBestPercent: listeningBest,
      bossesConquered: conquered.length,
      conjBlitzBest: await activity.bestScore(ActivityKind.conjBlitz) ?? 0,
    );
  }

  static Map<String, Object?> _decodeMap(String json) {
    try {
      final v = jsonDecode(json);
      return v is Map<String, Object?> ? v : const {};
    } on FormatException {
      return const {};
    }
  }
}

/// Kiểm tra và mở khoá huy hiệu. Mở khoá idempotent: chỉ ghi nếu chưa có, KHÔNG ghi đè `unlocked_at`.
class AchievementService {
  AchievementService({required this.progress, required this.clock, required this.stats});

  final ProgressDatabase progress;
  final Clock clock;
  final AchievementStatsSource stats;

  Future<Map<String, int>> _unlocked() async => {
    for (final r in await progress.select(progress.achievements).get()) r.achievementId: r.unlockedAt,
  };

  /// Đủ điều kiện mà chưa mở thì mở khoá; trả danh sách huy hiệu VỪA mở lần này (rỗng nếu không có gì mới).
  Future<List<AchievementDef>> checkAndUnlock() async {
    final s = await stats.load();
    return progress.transaction(() async {
      final have = await _unlocked();
      final fresh = [
        for (final d in achievementDefs)
          if (!have.containsKey(d.id) && d.isMet(s)) d,
      ];
      for (final d in fresh) {
        await progress
            .into(progress.achievements)
            .insert(
              AchievementsCompanion.insert(achievementId: d.id, unlockedAt: clock.nowMs()),
              mode: InsertMode.insertOrIgnore,
            );
      }
      return fresh;
    });
  }

  /// Toàn bộ huy hiệu theo thứ tự định nghĩa, kèm tiến độ hiện tại.
  Future<List<AchievementStatus>> statuses() async {
    final s = await stats.load();
    final have = await _unlocked();
    return [
      for (final d in achievementDefs) AchievementStatus(def: d, progress: d.progress(s), unlockedAt: have[d.id]),
    ];
  }
}
