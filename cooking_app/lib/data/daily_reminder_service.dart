import 'package:shared_preferences/shared_preferences.dart';

import '../core/services/timer_notification_service.dart';
import '../core/utils/clock.dart';
import '../core/utils/daily_reminder.dart';
import '../core/utils/week_dates.dart';
import '../models/cooking_stats.dart';
import '../models/stats_settings.dart';
import 'journal_repository.dart';
import 'meal_plan_repository.dart';
import 'recipe_repository.dart';

/// Nhắc nấu ăn hằng ngày: công tắc + giờ lưu trong prefs, đặt/huỷ thông báo id 3001.
/// Nội dung cố định tại lúc đặt nên [refresh] chạy lại mỗi lần mở app.
class DailyReminderService {
  DailyReminderService({
    required this._prefs,
    required this._notifications,
    required this._clock,
    required this._plan,
    required this._recipes,
    required this._journal,
  });

  static const String enabledKey = 'daily_reminder_enabled';
  static const String minutesKey = 'daily_reminder_minutes';

  final SharedPreferences _prefs;
  final TimerNotificationService _notifications;
  final Clock _clock;
  final MealPlanRepository _plan;
  final RecipeRepository _recipes;
  final JournalRepository _journal;

  /// Mặc định TẮT.
  bool get enabled => _prefs.getBool(enabledKey) ?? false;

  int get minutes =>
      clampReminderMinutes(_prefs.getInt(minutesKey) ?? defaultReminderMinutes);

  /// Bật → xin quyền rồi đặt lịch; tắt → huỷ. Trả true nếu đã được cấp quyền
  /// thông báo (hoặc đang tắt).
  Future<bool> setEnabled(bool value) async {
    await _prefs.setBool(enabledKey, value);
    if (!value) {
      await _notifications.cancel(dailyReminderNotificationId);
      return true;
    }
    final granted = await _notifications.requestPermission();
    await _schedule();
    return granted;
  }

  /// Đổi giờ; đặt lại lịch nếu đang bật.
  Future<void> setMinutes(int value) async {
    await _prefs.setInt(minutesKey, clampReminderMinutes(value));
    if (enabled) await _schedule();
  }

  /// Gọi khi mở app: đang bật thì đặt lại (cập nhật nội dung); đang tắt thì không làm gì.
  Future<void> refresh() async {
    if (enabled) await _schedule();
  }

  Future<void> _schedule() async {
    final now = _clock.now();
    final fireAt = nextDailyOccurrence(now, minutes);
    final titles = <String>[];
    try {
      final key = dateKey(fireAt);
      final seen = <String>{};
      for (final e in await _plan.listRange(key, key)) {
        if (!seen.add(e.recipeId)) continue;
        // Món đã xoá khỏi thư viện thì bỏ qua.
        final r = await _recipes.getById(e.recipeId);
        if (r != null) titles.add(r.title);
      }
    } on Object {
      // Không đọc được thực đơn: vẫn nhắc bằng nội dung chung.
    }
    var streak = 0;
    try {
      final stats = computeCookingStats(
        await _journal.cookLogs(),
        now,
        const StatsSettings(),
      );
      streak = streakAtReminder(
        now: now,
        fireAt: fireAt,
        currentStreak: stats.currentStreak,
        cookedToday: stats.cookedToday,
      );
    } on Object {
      // Không tính được chuỗi: dùng nội dung không kèm số ngày.
    }
    final msg = buildReminderMessage(menuTitles: titles, streak: streak);
    await _notifications.schedule(
      id: dailyReminderNotificationId,
      title: msg.title,
      body: msg.body,
      atMs: fireAt.millisecondsSinceEpoch,
      channel: NotificationChannelKind.dailyReminder,
    );
  }
}
