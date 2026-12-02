import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:jpstudy/data/srs/srs_scheduler.dart';
import 'package:jpstudy/data/stats/stats_calculator.dart';
import 'package:jpstudy/data/stats/stats_repository.dart';

import '../support/pack_fixtures.dart';

DateTime d(int y, int m, int day) => DateTime.utc(y, m, day);

int ms(int y, int m, int day, [int h = 12, int min = 0]) => DateTime.utc(y, m, day, h, min).millisecondsSinceEpoch;

void main() {
  group('localDate / countByDay', () {
    test('ngày địa phương theo múi giờ: 18:00 UTC+7 sang ngày hôm sau', () {
      const plus7 = Duration(hours: 7);
      expect(localDate(ms(2026, 11, 26, 16, 59), utcOffset: plus7), d(2026, 11, 26));
      expect(localDate(ms(2026, 11, 26, 17, 0), utcOffset: plus7), d(2026, 11, 27));
    });

    test('đếm theo ngày', () {
      final c = countByDay([ms(2026, 11, 26, 1), ms(2026, 11, 26, 10), ms(2026, 11, 27, 5)], utcOffset: Duration.zero);
      expect(c, {d(2026, 11, 26): 2, d(2026, 11, 27): 1});
    });
  });

  group('studyStreak', () {
    final today = d(2026, 11, 27);

    test('không có ngày nào → 0/0', () {
      expect(studyStreak({}, today), (current: 0, longest: 0));
    });

    test('chuỗi tính cả hôm nay', () {
      final r = studyStreak({d(2026, 11, 25), d(2026, 11, 26), d(2026, 11, 27)}, today);
      expect(r, (current: 3, longest: 3));
    });

    test('hôm nay chưa ôn nhưng hôm qua có → chuỗi vẫn còn', () {
      expect(studyStreak({d(2026, 11, 25), d(2026, 11, 26)}, today).current, 2);
    });

    test('đứt chuỗi ≥ 2 ngày → current 0; longest là chuỗi dài nhất trong quá khứ', () {
      final r = studyStreak({d(2026, 11, 1), d(2026, 11, 2), d(2026, 11, 3), d(2026, 11, 4), d(2026, 11, 20)}, today);
      expect(r, (current: 0, longest: 4));
    });

    test('qua ranh giới tháng/năm', () {
      final r = studyStreak({d(2025, 12, 30), d(2025, 12, 31), d(2026, 1, 1)}, d(2026, 1, 1));
      expect(r, (current: 3, longest: 3));
    });
  });

  group('buildHeatmap', () {
    // 27/11/2026 là thứ Sáu.
    final today = d(2026, 11, 27);

    test('20 cột × 7 hàng; cột cuối là tuần hiện tại; ô sau hôm nay là null; T2 là hàng đầu', () {
      final h = buildHeatmap({}, today);
      expect(h, hasLength(20));
      expect(h.every((w) => w.length == 7), isTrue);
      expect(h.last[0]!.date, d(2026, 11, 23)); // thứ Hai
      expect(h.last[4]!.date, today);
      expect(h.last[5], isNull);
      expect(h.last[6], isNull);
      expect(h.first[0]!.date, d(2026, 11, 23).subtract(const Duration(days: 7 * 19)));
    });

    test('mức màu: 0 khi không ôn, 1..4 theo tỷ lệ với ngày nhiều nhất', () {
      final h = buildHeatmap({today: 40, d(2026, 11, 26): 20, d(2026, 11, 25): 1, d(2026, 11, 24): 10}, today);
      expect(h.last[4]!.level, 4);
      expect(h.last[3]!.level, 2);
      expect(h.last[2]!.level, 1);
      expect(h.last[1]!.level, 1);
      expect(h.last[0]!.level, 0);
      expect(h.last[4]!.count, 40);
    });
  });

  group('retentionRate / groupCardStates / scoreSeries / nhắc sao lưu', () {
    test('tỷ lệ nhớ = rating ≥ 2 / tổng; rỗng → null', () {
      expect(retentionRate([]), isNull);
      expect(retentionRate([1, 2, 3, 4]), 0.75);
      expect(retentionRate([1, 1]), 0);
    });

    test('gộp trạng thái thẻ', () {
      final c = groupCardStates({
        SrsStates.newCard: 5,
        SrsStates.learning: 2,
        SrsStates.relearning: 1,
        SrsStates.review: 7,
      });
      expect((c.fresh, c.learning, c.review, c.total), (5, 3, 7, 15));
    });

    test('chuỗi điểm: lọc theo đề và sắp theo thời gian', () {
      ExamScorePoint pt(String uid, int day, int score) =>
          ExamScorePoint(examUid: uid, takenAt: d(2026, 11, day), score: score, passed: score >= 90);
      final all = [pt('a', 20, 100), pt('b', 5, 50), pt('a', 10, 80)];
      expect(scoreSeries(all).map((p) => p.score), [50, 80, 100]);
      expect(scoreSeries(all, examUid: 'a').map((p) => p.score), [80, 100]);
      expect(scoreSeries(all, examUid: 'zzz'), isEmpty);
    });

    test('nhắc sao lưu: chưa từng + có dữ liệu, hoặc quá 7 ngày', () {
      final now = d(2026, 11, 27);
      bool r(DateTime? last, {bool data = true}) => shouldRemindBackup(lastBackupAt: last, now: now, hasData: data);
      expect(r(null), isTrue);
      expect(r(null, data: false), isFalse, reason: 'app trống thì không cần nhắc');
      expect(r(now.subtract(const Duration(days: 7))), isFalse);
      expect(r(now.subtract(const Duration(days: 7, seconds: 1))), isTrue);
      expect(r(now.subtract(const Duration(days: 1))), isFalse);
    });
  });

  group('StatsRepository', () {
    late TestEnv env;
    setUp(() => env = TestEnv.create());
    tearDown(() async => env.dispose());

    StatsRepository repo() => StatsRepository(progress: env.progress, clock: env.clock, utcOffset: Duration.zero);

    Future<void> log(int at, int rating, {bool cram = false}) => env.progress
        .into(env.progress.reviewLogs)
        .insert(ReviewLogsCompanion.insert(itemUid: 'u', rating: rating, reviewedAt: at, isCram: Value(cram)));

    test('DB trống → toàn số 0, không lỗi', () async {
      final s = await repo().load();
      expect((s.currentStreak, s.longestStreak, s.totalReviews, s.cards.total), (0, 0, 0, 0));
      expect(s.retention30d, isNull);
      expect(s.examPoints, isEmpty);
    });

    test('Cram bị loại khỏi heatmap/chuỗi/tỷ lệ nhớ và đếm riêng; log cũ hơn 30 ngày không vào tỷ lệ nhớ', () async {
      // Clock cố định: 26/11/2026 12:00 UTC.
      await log(ms(2026, 11, 26, 8), 3);
      await log(ms(2026, 11, 26, 9), 1);
      await log(ms(2026, 11, 25, 9), 2);
      await log(ms(2026, 11, 24, 9), 4, cram: true);
      await log(ms(2026, 11, 20, 9), 3, cram: true);
      await log(ms(2026, 9, 1, 9), 1); // quá 30 ngày
      final s = await repo().load();
      expect(s.currentStreak, 2);
      expect(s.longestStreak, 2);
      expect(s.totalReviews, 4);
      expect(s.reviews30d, 3);
      expect(s.retention30d, closeTo(2 / 3, 1e-9));
      expect(s.cramReviews30d, 2);
      final todayCell = s.heatmap.last[3]!; // 26/11/2026 là thứ Năm
      expect((todayCell.date, todayCell.count), (d(2026, 11, 26), 2));
      expect(s.heatmap.last[1]!.count, 0, reason: 'ngày 24/11 chỉ có log cram → không tính');
    });

    test('đếm thẻ theo trạng thái và lấy điểm thi theo thời gian', () async {
      Future<void> card(String uid, int state) => env.progress
          .into(env.progress.srsCards)
          .insert(
            SrsCardsCompanion.insert(itemUid: uid, itemType: 'vocab', dueAt: 0, createdAt: 0, state: Value(state)),
          );
      await card('a', SrsStates.newCard);
      await card('b', SrsStates.learning);
      await card('c', SrsStates.review);
      await card('d', SrsStates.review);
      await card('e', SrsStates.relearning);
      Future<void> attempt(String exam, int score, bool pass, int at) => env.progress
          .into(env.progress.examAttempts)
          .insert(
            ExamAttemptsCompanion.insert(
              examUid: exam,
              mode: 'real',
              answersJson: '{}',
              groupScoresJson: '{}',
              totalScore: score,
              isPassed: pass,
              durationSec: 60,
              takenAt: at,
            ),
          );
      await attempt('e1', 120, true, ms(2026, 11, 20));
      await attempt('e1', 70, false, ms(2026, 11, 10));
      final s = await repo().load();
      expect((s.cards.fresh, s.cards.learning, s.cards.review), (1, 2, 2));
      expect(s.examPoints.map((p) => p.score), [70, 120], reason: 'sắp theo thời gian tăng dần');
      expect(s.examPoints.map((p) => p.passed), [false, true]);
    });
  });
}
