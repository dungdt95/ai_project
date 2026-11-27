import '../../core/clock.dart';
import '../progress_db/progress_database.dart';
import '../settings/settings_repository.dart';
import '../stats/stats_calculator.dart';
import 'habit_calculator.dart';

/// Ảnh chụp thói quen hôm nay cho Home/Thống kê.
class HabitSnapshot {
  const HabitSnapshot({
    required this.goal,
    required this.todayCount,
    required this.currentStreak,
    required this.longestStreak,
    required this.freezes,
  });

  final int goal, todayCount;

  /// Chuỗi "ngày đạt mục tiêu hoặc ngày có băng".
  final int currentStreak, longestStreak;
  final int freezes;

  bool get goalReached => todayCount >= goal;

  /// 0..1 cho vòng tròn mục tiêu.
  double get progress => goal <= 0 ? 0 : (todayCount / goal).clamp(0.0, 1.0);
}

/// Mục tiêu ngày + chuỗi có băng bảo vệ (M6.5). Số lượt/ngày luôn tính từ `review_logs` (kể cả cram),
/// chỉ lưu ngày dùng băng và số băng còn lại (DEV_RULES §8.2). Không đụng `srs_cards` (§8.1).
class HabitService {
  HabitService({required this.progress, required this.clock, this.utcOffset});

  final ProgressDatabase progress;
  final Clock clock;

  /// Chỉ để test (giả lập múi giờ); null = múi giờ máy.
  final Duration? utcOffset;

  DateTime get _today => localDate(clock.nowMs(), utcOffset: utcOffset);

  Future<int> _intSetting(String key, int fallback) async =>
      int.tryParse(await progress.getSetting(key) ?? '') ?? fallback;

  Future<int> goal() async => snapToChoice(
    await _intSetting(SettingKeys.dailyCardGoal, defaultDailyCardGoal),
    dailyCardGoalChoices,
    defaultDailyCardGoal,
  );

  Future<int> freezes() async => (await _intSetting(SettingKeys.streakFreezesCount, 0)).clamp(0, maxStreakFreezes);

  Future<Map<DateTime, int>> _countsByDay() async {
    final t = progress.reviewLogs;
    final q = progress.selectOnly(t)..addColumns([t.reviewedAt]);
    return countByDay([for (final r in await q.get()) r.read(t.reviewedAt)!], utcOffset: utcOffset);
  }

  Future<Set<DateTime>> _freezeDays() async {
    final rows = await progress.select(progress.streakFreezeDays).get();
    return {for (final r in rows) ?parseDayKey(r.day)};
  }

  Future<List<GoalEntry>> _goalHistory() async =>
      decodeGoalHistory(await progress.getSetting(SettingKeys.dailyGoalHistory));

  /// Ngày giữ chuỗi = ngày đạt mục tiêu (theo mục tiêu của ngày đó) hoặc ngày đã dùng băng.
  Future<Set<DateTime>> _keepDays(Map<DateTime, int> counts, int goal, DateTime today) async => {
    ...goalDaysWithHistory(counts, history: await _goalHistory(), currentGoal: goal, today: today),
    ...await _freezeDays(),
  };

  /// Đổi mục tiêu ngày: ghi `daily_card_goal` + mốc lịch sử (không áp ngược lên ngày đã qua).
  Future<void> setGoal(int newGoal) => progress.transaction(() async {
    final g = snapToChoice(newGoal, dailyCardGoalChoices, defaultDailyCardGoal);
    final old = await goal();
    final h = withGoalChange(await _goalHistory(), today: _today, oldGoal: old, newGoal: g);
    await progress.setSetting(SettingKeys.dailyGoalHistory, encodeGoalHistory(h));
    await progress.setSetting(SettingKeys.dailyCardGoal, g.toString());
  });

  /// Số lượt ôn trong ngày địa phương hiện tại (gồm cả cram).
  Future<int> todayActivity() async => (await _countsByDay())[_today] ?? 0;

  /// Tự dùng băng cho các ngày bị lỡ và tặng băng ở mốc 7 ngày. Idempotent: chạy lại không trừ/tặng thêm.
  Future<void> reconcile() => progress.transaction(() async {
    final today = _today;
    final goal = await this.goal();
    final counts = await _countsByDay();
    var freezes = await this.freezes();
    final keep = await _keepDays(counts, goal, today);

    final toFreeze = daysToFreeze(keepDays: keep, today: today, freezesAvailable: freezes);
    for (final d in toFreeze) {
      await progress
          .into(progress.streakFreezeDays)
          .insertOnConflictUpdate(StreakFreezeDaysCompanion.insert(day: dayKey(d), usedAt: clock.nowMs()));
      keep.add(d);
      freezes--;
    }

    final streak = studyStreak(keep, today).current;
    final lastAward = await progress.getSetting(SettingKeys.lastFreezeAwardDay);
    if (shouldAwardFreeze(
      todayAchieved: (counts[today] ?? 0) >= goal,
      currentStreak: streak,
      lastAwardDay: lastAward,
      today: today,
      freezes: freezes,
    )) {
      freezes++;
      await progress.setSetting(SettingKeys.lastFreezeAwardDay, dayKey(today));
    }
    if (freezes != await this.freezes()) {
      await progress.setSetting(SettingKeys.streakFreezesCount, freezes.toString());
    }
  });

  Future<HabitSnapshot> snapshot() async {
    final today = _today;
    final goal = await this.goal();
    final counts = await _countsByDay();
    final keep = await _keepDays(counts, goal, today);
    final streak = studyStreak(keep, today);
    return HabitSnapshot(
      goal: goal,
      todayCount: counts[today] ?? 0,
      currentStreak: streak.current,
      longestStreak: streak.longest,
      freezes: await freezes(),
    );
  }

  /// Ghi kết quả một hoạt động có điểm (vd Học nhanh 3 phút).
  Future<void> recordActivity({
    required String kind,
    required String scopeKey,
    required int score,
    required int maxScore,
    required int durationMs,
  }) => progress
      .into(progress.activityRecords)
      .insert(
        ActivityRecordsCompanion.insert(
          kind: kind,
          scopeKey: scopeKey,
          score: score,
          maxScore: maxScore,
          durationMs: durationMs,
          at: clock.nowMs(),
        ),
      );
}
