import 'package:drift/drift.dart';

import '../../core/clock.dart';
import '../progress_db/progress_database.dart';
import 'stats_calculator.dart';

/// Số liệu thống kê đã tính sẵn cho màn hình Thống kê.
class StatsSnapshot {
  const StatsSnapshot({
    required this.heatmap,
    required this.currentStreak,
    required this.longestStreak,
    required this.totalReviews,
    required this.cards,
    required this.retention30d,
    required this.reviews30d,
    required this.cramReviews30d,
    required this.examPoints,
  });

  final List<List<HeatCell?>> heatmap;
  final int currentStreak, longestStreak;

  /// Tổng lượt ôn (không tính cram) trong toàn bộ lịch sử.
  final int totalReviews;
  final CardStateCounts cards;

  /// Tỷ lệ nhớ 30 ngày gần nhất (null nếu chưa có lượt nào).
  final double? retention30d;
  final int reviews30d;

  /// Lượt Cram 30 ngày — hiển thị riêng, KHÔNG vào heatmap/chuỗi/tỷ lệ nhớ (Cram không đổi lịch SRS).
  final int cramReviews30d;
  final List<ExamScorePoint> examPoints;
}

class StatsRepository {
  StatsRepository({required this.progress, required this.clock, this.utcOffset, this.heatmapWeeks = 20});

  final ProgressDatabase progress;
  final Clock clock;

  /// Chỉ để test (giả lập múi giờ); null = múi giờ máy.
  final Duration? utcOffset;
  final int heatmapWeeks;

  Future<StatsSnapshot> load() async {
    final now = clock.now();
    final today = localDate(now.millisecondsSinceEpoch, utcOffset: utcOffset);
    final since30 = today.subtract(const Duration(days: 29));

    final logs = progress.reviewLogs;
    final nonCram = await (progress.select(logs)..where((t) => t.isCram.equals(false))).get();
    final cram30 = await (progress.select(logs)..where((t) => t.isCram.equals(true))).get();
    final counts = countByDay(nonCram.map((r) => r.reviewedAt), utcOffset: utcOffset);
    final streak = studyStreak(counts.keys.toSet(), today);
    final last30 = nonCram.where((r) => !localDate(r.reviewedAt, utcOffset: utcOffset).isBefore(since30)).toList();

    final cards = progress.srsCards;
    final stateCol = cards.state;
    final countCol = cards.itemUid.count();
    final byState = {
      for (final r
          in await (progress.selectOnly(cards)
                ..addColumns([stateCol, countCol])
                ..groupBy([stateCol]))
              .get())
        r.read(stateCol)!: r.read(countCol)!,
    };

    final attempts = await (progress.select(
      progress.examAttempts,
    )..orderBy([(t) => OrderingTerm.asc(t.takenAt)])).get();

    return StatsSnapshot(
      heatmap: buildHeatmap(counts, today, weeks: heatmapWeeks),
      currentStreak: streak.current,
      longestStreak: streak.longest,
      totalReviews: nonCram.length,
      cards: groupCardStates(byState),
      retention30d: retentionRate(last30.map((r) => r.rating)),
      reviews30d: last30.length,
      cramReviews30d: cram30.where((r) => !localDate(r.reviewedAt, utcOffset: utcOffset).isBefore(since30)).length,
      examPoints: [
        for (final a in attempts)
          ExamScorePoint(
            examUid: a.examUid,
            takenAt: DateTime.fromMillisecondsSinceEpoch(a.takenAt, isUtc: true).toLocal(),
            score: a.totalScore,
            passed: a.isPassed,
          ),
      ],
    );
  }
}
