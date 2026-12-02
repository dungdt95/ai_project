import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpack_core/jpack_core.dart' show ScoreGroup;
import 'package:jpstudy/core/clock.dart';
import 'package:jpstudy/data/achievements/achievement_defs.dart';
import 'package:jpstudy/data/achievements/achievement_service.dart';
import 'package:jpstudy/data/games/activity_repository.dart';
import 'package:jpstudy/data/games/kanji_wall.dart';
import 'package:jpstudy/data/habit/habit_service.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:jpstudy/data/settings/settings_repository.dart';
import 'package:jpstudy/data/srs/srs_scheduler.dart';

import '../support/pack_fixtures.dart';

class _FakeStats implements AchievementStatsSource {
  _FakeStats(this.value);

  AchievementStats value;

  @override
  Future<AchievementStats> load() async => value;
}

void main() {
  group('7 huy hiệu: điều kiện thuần (biên mở khoá)', () {
    bool met(String id, AchievementStats s) => achievementById(id)!.isMet(s);

    test('có đúng 7 huy hiệu, id duy nhất, có tên và mô tả', () {
      expect(achievementDefs, hasLength(7));
      expect({for (final d in achievementDefs) d.id}, hasLength(7));
      for (final d in achievementDefs) {
        expect(d.title, isNotEmpty);
        expect(d.description, isNotEmpty);
      }
    });

    test('chưa có dữ liệu: không huy hiệu nào đạt', () {
      for (final d in achievementDefs) {
        expect(d.isMet(const AchievementStats()), isFalse, reason: d.id);
      }
    });

    test('streak_7: chuỗi mục tiêu ≥ 7 ngày', () {
      expect(met('streak_7', const AchievementStats(goalStreakDays: 6)), isFalse);
      expect(met('streak_7', const AchievementStats(goalStreakDays: 7)), isTrue);
      expect(met('streak_7', const AchievementStats(goalStreakDays: 30)), isTrue);
    });

    test('long_term_100: ≥ 100 thẻ stability > 30 ngày', () {
      expect(met('long_term_100', const AchievementStats(longTermCards: 99)), isFalse);
      expect(met('long_term_100', const AchievementStats(longTermCards: 100)), isTrue);
    });

    test('kanji_wall_full: phủ xanh 100% của một gói; gói không có Kanji không tính', () {
      expect(met('kanji_wall_full', const AchievementStats(kanjiRemembered: 9, kanjiTotal: 10)), isFalse);
      expect(met('kanji_wall_full', const AchievementStats(kanjiRemembered: 10, kanjiTotal: 10)), isTrue);
      expect(met('kanji_wall_full', const AchievementStats()), isFalse, reason: '0/0 không phải phủ xanh');
    });

    test('strict_pass: đỗ ít nhất một đề Thi thật', () {
      expect(met('strict_pass', const AchievementStats()), isFalse);
      expect(met('strict_pass', const AchievementStats(strictPasses: 1)), isTrue);
    });

    test('listening_80: nhóm Nghe ≥ 80% trong một lượt', () {
      expect(met('listening_80', const AchievementStats(listeningBestPercent: 79)), isFalse);
      expect(met('listening_80', const AchievementStats(listeningBestPercent: 80)), isTrue);
    });

    test('boss_5: chinh phục ≥ 5 Boss', () {
      expect(met('boss_5', const AchievementStats(bossesConquered: 4)), isFalse);
      expect(met('boss_5', const AchievementStats(bossesConquered: 5)), isTrue);
    });

    test('conj_20: kỷ lục Chia thể ≥ 20', () {
      expect(met('conj_20', const AchievementStats(conjBlitzBest: 19)), isFalse);
      expect(met('conj_20', const AchievementStats(conjBlitzBest: 20)), isTrue);
    });

    test('tiến độ x/y được kẹp trong [0, đích]', () {
      final p = achievementById('boss_5')!.progress(const AchievementStats(bossesConquered: 3));
      expect((p.current, p.target), (3, 5));
      expect(p.fraction, closeTo(0.6, 1e-9));
      final over = achievementById('boss_5')!.progress(const AchievementStats(bossesConquered: 99));
      expect(over.current, 5);
      final k = achievementById('kanji_wall_full')!.progress(const AchievementStats(kanjiRemembered: 4, kanjiTotal: 8));
      expect((k.current, k.target), (4, 8));
    });

    test('listeningPercent: đọc đúng nhóm Nghe, làm tròn xuống, thiếu nhóm/điểm → null', () {
      const groups = [
        ScoreGroup(id: 'lang_reading', title: 'Đọc', max: 120, cutoff: 38),
        ScoreGroup(id: 'listening', title: 'Nghe hiểu', max: 60, cutoff: 19),
      ];
      expect(listeningPercent({'listening': 48}, groups), 80);
      expect(listeningPercent({'listening': 47}, groups), 78);
      expect(listeningPercent({'listening': 60}, groups), 100);
      expect(listeningPercent({'lang_reading': 100}, groups), isNull);
      expect(listeningPercent({'listening': 10}, const [ScoreGroup(id: 'x', title: 'Y', max: 10, cutoff: 1)]), isNull);
      expect(
        listeningPercent({'listening': 5}, const [ScoreGroup(id: 'listening', title: 'N', max: 0, cutoff: 0)]),
        isNull,
      );
    });
  });

  group('AchievementService: mở khoá idempotent', () {
    late ProgressDatabase db;
    late FixedClock clock;
    late _FakeStats stats;
    late AchievementService svc;

    setUp(() {
      db = ProgressDatabase(NativeDatabase.memory());
      clock = FixedClock(DateTime.utc(2026, 11, 28, 9));
      stats = _FakeStats(const AchievementStats());
      svc = AchievementService(progress: db, clock: clock, stats: stats);
    });
    tearDown(() => db.close());

    test('chưa đủ điều kiện: không ghi gì', () async {
      expect(await svc.checkAndUnlock(), isEmpty);
      expect(await db.select(db.achievements).get(), isEmpty);
    });

    test('mở khoá đúng huy hiệu đạt, ghi thời điểm theo Clock; kiểm lại không mở thêm lần nữa', () async {
      stats.value = const AchievementStats(strictPasses: 1, conjBlitzBest: 25);
      final first = await svc.checkAndUnlock();
      expect({for (final d in first) d.id}, {'strict_pass', 'conj_20'});
      final at = clock.nowMs();
      expect(
        {for (final r in await db.select(db.achievements).get()) r.achievementId: r.unlockedAt},
        {'strict_pass': at, 'conj_20': at},
      );

      clock.value = clock.value.add(const Duration(days: 3));
      expect(await svc.checkAndUnlock(), isEmpty, reason: 'idempotent: không báo lại');
      final rows = await db.select(db.achievements).get();
      expect(rows, hasLength(2));
      expect(rows.every((r) => r.unlockedAt == at), isTrue, reason: 'không ghi đè unlocked_at');
    });

    test('mở khoá thêm huy hiệu mới sau đó; cái cũ giữ nguyên thời điểm', () async {
      stats.value = const AchievementStats(strictPasses: 1);
      await svc.checkAndUnlock();
      final t0 = clock.nowMs();
      clock.value = clock.value.add(const Duration(hours: 5));
      stats.value = const AchievementStats(strictPasses: 1, bossesConquered: 5);
      expect([for (final d in await svc.checkAndUnlock()) d.id], ['boss_5']);
      final byId = {for (final r in await db.select(db.achievements).get()) r.achievementId: r.unlockedAt};
      expect(byId['strict_pass'], t0);
      expect(byId['boss_5'], clock.nowMs());
    });

    test('đã mở rồi thì điều kiện tụt xuống (vd chuỗi đứt) vẫn giữ huy hiệu', () async {
      stats.value = const AchievementStats(goalStreakDays: 7);
      await svc.checkAndUnlock();
      stats.value = const AchievementStats(goalStreakDays: 0);
      expect(await svc.checkAndUnlock(), isEmpty);
      final s = (await svc.statuses()).firstWhere((s) => s.def.id == 'streak_7');
      expect(s.isUnlocked, isTrue);
    });

    test('statuses: đủ 7 mục theo thứ tự định nghĩa, kèm tiến độ và trạng thái mở', () async {
      stats.value = const AchievementStats(bossesConquered: 2, conjBlitzBest: 20);
      await svc.checkAndUnlock();
      final list = await svc.statuses();
      expect([for (final s in list) s.def.id], [for (final d in achievementDefs) d.id]);
      final boss = list.firstWhere((s) => s.def.id == 'boss_5');
      expect((boss.isUnlocked, boss.progress.current, boss.progress.target), (false, 2, 5));
      expect(list.firstWhere((s) => s.def.id == 'conj_20').isUnlocked, isTrue);
    });
  });

  group('DbAchievementStatsSource: số liệu thật từ progress.db', () {
    late ProgressDatabase db;
    late FixedClock clock;
    var kanji = <KanjiWallSummary>[];
    var groups = <String, List<ScoreGroup>>{};

    DbAchievementStatsSource source() => DbAchievementStatsSource(
      progress: db,
      habit: HabitService(progress: db, clock: clock, utcOffset: Duration.zero),
      activity: ActivityRepository(progress: db, clock: clock),
      kanjiSummaries: () async => kanji,
      examGroups: () async => groups,
    );

    Future<void> card(String uid, {required int state, required double stability}) => db
        .into(db.srsCards)
        .insert(
          SrsCardsCompanion.insert(
            itemUid: uid,
            itemType: 'vocab',
            dueAt: 0,
            createdAt: 0,
            state: Value(state),
            stability: Value(stability),
          ),
        );

    Future<void> attempt({required String mode, required bool passed, String scores = '{}', String exam = 'e1'}) => db
        .into(db.examAttempts)
        .insert(
          ExamAttemptsCompanion.insert(
            examUid: exam,
            mode: mode,
            answersJson: '{}',
            groupScoresJson: scores,
            totalScore: 100,
            isPassed: passed,
            durationSec: 60,
            takenAt: clock.nowMs(),
          ),
        );

    Future<void> record(String kind, String scope, int score, int max) => ActivityRepository(
      progress: db,
      clock: clock,
    ).record(kind: kind, scopeKey: scope, score: score, maxScore: max, durationMs: 1000);

    setUp(() {
      db = ProgressDatabase(NativeDatabase.memory());
      clock = FixedClock(DateTime.utc(2026, 11, 13, 12));
      kanji = [];
      groups = {};
    });
    tearDown(() => db.close());

    test('DB trống: mọi số liệu bằng 0', () async {
      final s = await source().load();
      expect((s.goalStreakDays, s.longTermCards, s.kanjiTotal, s.strictPasses), (0, 0, 0, 0));
      expect((s.listeningBestPercent, s.bossesConquered, s.conjBlitzBest), (0, 0, 0));
    });

    test('thẻ nhớ lâu: chỉ state ôn tập và stability > 30 (đúng 30 chưa tính)', () async {
      await card('a', state: SrsStates.review, stability: 30.01);
      await card('b', state: SrsStates.review, stability: 30);
      await card('c', state: SrsStates.learning, stability: 99);
      await card('d', state: SrsStates.review, stability: 200);
      expect((await source().load()).longTermCards, 2);
    });

    test('Kanji Wall: lấy gói phủ cao nhất; gói rỗng bị bỏ qua', () async {
      kanji = [
        KanjiWallSummary.of([KanjiTier.mastered, KanjiTier.unseen]),
        KanjiWallSummary.of([KanjiTier.recalled, KanjiTier.recalled, KanjiTier.learning]),
        KanjiWallSummary.of([]),
      ];
      var s = await source().load();
      expect((s.kanjiRemembered, s.kanjiTotal), (2, 3));
      kanji = [
        KanjiWallSummary.of([KanjiTier.mastered, KanjiTier.recalled]),
      ];
      s = await source().load();
      expect(achievementById('kanji_wall_full')!.isMet(s), isTrue);
    });

    test('Thi thật + đỗ mới tính; Luyện tập đỗ hoặc Thi thật trượt thì không', () async {
      await attempt(mode: 'practice', passed: true);
      await attempt(mode: 'strict', passed: false);
      expect((await source().load()).strictPasses, 0);
      await attempt(mode: 'strict', passed: true);
      expect((await source().load()).strictPasses, 1);
    });

    test('nhóm Nghe: lấy % cao nhất trong mọi lượt (mọi chế độ); đề không còn thì bỏ qua', () async {
      groups = {
        'e1': const [ScoreGroup(id: 'listening', title: 'Nghe hiểu', max: 60, cutoff: 19)],
      };
      await attempt(mode: 'practice', passed: false, scores: '{"listening":30}');
      await attempt(mode: 'strict', passed: false, scores: '{"listening":48}');
      await attempt(mode: 'strict', passed: false, scores: '{"listening":12}');
      await attempt(mode: 'strict', passed: true, scores: '{"listening":60}', exam: 'khong_con');
      await attempt(mode: 'strict', passed: false, scores: 'hỏng');
      expect((await source().load()).listeningBestPercent, 80);
    });

    test('Boss: đếm số cụm khác nhau đã đạt ≥ 80% (đạt nhiều lần vẫn tính 1)', () async {
      await record(ActivityKind.boss, 'boss:p:1', 12, 15); // 80% đạt
      await record(ActivityKind.boss, 'boss:p:1', 15, 15); // cùng cụm
      await record(ActivityKind.boss, 'boss:p:2', 11, 15); // 73% chưa đạt
      await record(ActivityKind.boss, 'boss:p:3', 15, 15);
      expect((await source().load()).bossesConquered, 2);
    });

    test('kỷ lục Chia thể = điểm cao nhất; các trò khác không lẫn vào', () async {
      await record(ActivityKind.conjBlitz, 'all', 12, 15);
      await record(ActivityKind.conjBlitz, 'pack:x', 21, 25);
      await record(ActivityKind.speedMatch, 'all', 99, 99);
      expect((await source().load()).conjBlitzBest, 21);
    });

    test('chuỗi mục tiêu: 7 ngày liên tiếp đạt mục tiêu → streak_7 mở; 6 ngày thì chưa', () async {
      await db.setSetting(SettingKeys.dailyCardGoal, '15');
      Future<void> day(int d) async {
        for (var i = 0; i < 15; i++) {
          await db
              .into(db.reviewLogs)
              .insert(
                ReviewLogsCompanion.insert(
                  itemUid: 'u$i',
                  rating: 3,
                  reviewedAt: DateTime.utc(2026, 11, d, 10).millisecondsSinceEpoch + i,
                ),
              );
        }
      }

      for (var d = 8; d <= 13; d++) {
        await day(d);
      }
      var s = await source().load();
      expect(s.goalStreakDays, 6);
      expect(achievementById('streak_7')!.isMet(s), isFalse);
      await day(7);
      s = await source().load();
      expect(s.goalStreakDays, 7);
      expect(achievementById('streak_7')!.isMet(s), isTrue);
    });

    test('kiểm huy hiệu không đụng srs_cards / review_logs (DEV_RULES §8.1)', () async {
      await card('a', state: SrsStates.review, stability: 50);
      final svc = AchievementService(progress: db, clock: clock, stats: source());
      final before = await db.select(db.srsCards).get();
      await svc.checkAndUnlock();
      await svc.statuses();
      final after = await db.select(db.srsCards).get();
      expect(after.map((c) => (c.itemUid, c.stability, c.dueAt, c.state)), [
        for (final c in before) (c.itemUid, c.stability, c.dueAt, c.state),
      ]);
      expect(await db.select(db.reviewLogs).get(), isEmpty);
    });
  });
}
