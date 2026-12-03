import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/daily_reminder.dart';
import '../models/achievement_badges.dart';
import '../models/cooking_stats.dart';
import '../models/skill.dart';
import '../models/stats_settings.dart';
import 'daily_reminder_service.dart';
import 'journal_providers.dart';
import 'plan_providers.dart';
import 'providers.dart';
import 'skill_providers.dart';
import 'stats_settings_store.dart';

final statsSettingsStoreProvider = Provider<StatsSettingsStore>(
  (ref) => StatsSettingsStore(ref.watch(sharedPreferencesProvider)),
);

class StatsSettingsNotifier extends Notifier<StatsSettings> {
  @override
  StatsSettings build() => ref.watch(statsSettingsStoreProvider).load();

  Future<void> update(StatsSettings value) async {
    state = value;
    await ref.read(statsSettingsStoreProvider).save(value);
  }
}

final statsSettingsProvider =
    NotifierProvider<StatsSettingsNotifier, StatsSettings>(
      StatsSettingsNotifier.new,
    );

/// Thống kê nấu ăn tính lại khi nhật ký, món hoặc giá ước tính đổi.
final cookingStatsProvider = FutureProvider.autoDispose<CookingStats>((
  ref,
) async {
  ref.watch(journalRevisionProvider);
  ref.watch(recipeRevisionProvider);
  final settings = ref.watch(statsSettingsProvider);
  final now = ref.watch(clockProvider).now();
  final logs = await ref.watch(journalRepositoryProvider).cookLogs();
  return computeCookingStats(logs, now, settings);
});

/// Thống kê + huy hiệu cho màn Thống kê.
class CookingOverview {
  const CookingOverview(this.stats, this.badges);

  final CookingStats stats;
  final List<BadgeStatus> badges;
}

final cookingOverviewProvider = FutureProvider.autoDispose<CookingOverview>((
  ref,
) async {
  final stats = await ref.watch(cookingStatsProvider.future);
  ref.watch(planRevisionProvider);
  ref.watch(skillRevisionProvider);
  final journalNotes = await ref
      .watch(journalRepositoryProvider)
      .countWithPhotoOrNote();
  final planDates = await ref.watch(mealPlanRepositoryProvider).allDates();
  // Lộ trình lỗi không được làm hỏng cả màn thống kê: coi như chưa xong cấp nào.
  var levels = <String, LevelProgress>{};
  try {
    final content = await ref.watch(skillContentProvider.future);
    final done = (await ref.watch(skillProgressProvider.future)).keys.toSet();
    levels = {
      for (final l in content.levels) l.id: content.levelProgress(l.id, done),
    };
  } on Object {
    levels = {};
  }
  return CookingOverview(
    stats,
    computeBadges(
      stats: stats,
      levels: levels,
      journalNotes: journalNotes,
      planWeekEntries: maxPlanEntriesInWeek(planDates),
    ),
  );
});

// ---- Nhắc nấu ăn hằng ngày ----

final dailyReminderServiceProvider = Provider<DailyReminderService>(
  (ref) => DailyReminderService(
    prefs: ref.watch(sharedPreferencesProvider),
    notifications: ref.watch(timerNotificationServiceProvider),
    clock: ref.watch(clockProvider),
    plan: ref.watch(mealPlanRepositoryProvider),
    recipes: ref.watch(recipeRepositoryProvider),
    journal: ref.watch(journalRepositoryProvider),
  ),
);

class DailyReminderState {
  const DailyReminderState({required this.enabled, required this.minutes});

  final bool enabled;
  final int minutes;
}

class DailyReminderController extends Notifier<DailyReminderState> {
  @override
  DailyReminderState build() {
    // Đọc thẳng prefs để màn Cài đặt chỉ hiển thị không phụ thuộc dịch vụ thông báo.
    final prefs = ref.read(sharedPreferencesProvider);
    return DailyReminderState(
      enabled: prefs.getBool(DailyReminderService.enabledKey) ?? false,
      minutes: clampReminderMinutes(
        prefs.getInt(DailyReminderService.minutesKey) ?? defaultReminderMinutes,
      ),
    );
  }

  /// Trả false nếu chưa được cấp quyền thông báo khi bật.
  Future<bool> setEnabled(bool value) async {
    state = DailyReminderState(enabled: value, minutes: state.minutes);
    return ref.read(dailyReminderServiceProvider).setEnabled(value);
  }

  Future<void> setMinutes(int minutes) async {
    final m = clampReminderMinutes(minutes);
    state = DailyReminderState(enabled: state.enabled, minutes: m);
    await ref.read(dailyReminderServiceProvider).setMinutes(m);
  }
}

final dailyReminderProvider =
    NotifierProvider<DailyReminderController, DailyReminderState>(
      DailyReminderController.new,
    );
