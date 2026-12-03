// Nhắc nấu ăn hằng ngày (PLAN_PHASE3 §4.3). Thuần Dart.

/// Id cố định của thông báo nhắc hằng ngày (dải riêng 3001, DEV_RULES §11.8).
const int dailyReminderNotificationId = 3001;

/// 17:00.
const int defaultReminderMinutes = 17 * 60;

int clampReminderMinutes(int minutes) => minutes.clamp(0, 24 * 60 - 1);

/// Lần nhắc kế tiếp: hôm nay lúc [minutesOfDay] nếu còn ở tương lai, ngược lại
/// ngày mai (kể cả khi bằng đúng giờ hiện tại).
DateTime nextDailyOccurrence(DateTime now, int minutesOfDay) {
  final m = clampReminderMinutes(minutesOfDay);
  final today = DateTime(now.year, now.month, now.day, m ~/ 60, m % 60);
  return today.isAfter(now)
      ? today
      : DateTime(now.year, now.month, now.day + 1, m ~/ 60, m % 60);
}

/// Streak sẽ hiển thị khi thông báo nổ lúc [fireAt]. Lần nhắc ở ngày mai mà hôm
/// nay chưa nấu thì chuỗi đã đứt nên là 0.
int streakAtReminder({
  required DateTime now,
  required DateTime fireAt,
  required int currentStreak,
  required bool cookedToday,
}) {
  final sameDay =
      fireAt.year == now.year &&
      fireAt.month == now.month &&
      fireAt.day == now.day;
  if (sameDay || cookedToday) return currentStreak;
  return 0;
}

class ReminderMessage {
  const ReminderMessage(this.title, this.body);

  final String title;
  final String body;
}

/// Ưu tiên "Hôm nay thực đơn có: …" nếu có thực đơn; không thì nhắc giữ chuỗi.
ReminderMessage buildReminderMessage({
  required List<String> menuTitles,
  required int streak,
}) {
  const title = 'Đến giờ vào bếp rồi!';
  final dishes = [
    for (final t in menuTitles)
      if (t.trim().isNotEmpty) t.trim(),
  ];
  if (dishes.isNotEmpty) {
    final shown = dishes.take(3).join(', ');
    final more = dishes.length > 3 ? ' và ${dishes.length - 3} món nữa' : '';
    return ReminderMessage(title, 'Hôm nay thực đơn có: $shown$more.');
  }
  if (streak > 0) {
    return ReminderMessage(
      title,
      'Giữ chuỗi 🔥 $streak ngày — hôm nay nấu gì?',
    );
  }
  return const ReminderMessage(
    title,
    'Hôm nay nấu gì? Mở Bếp Nhà AI để chọn món nhé.',
  );
}

/// "17:00".
String formatReminderTime(int minutesOfDay) {
  final m = clampReminderMinutes(minutesOfDay);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(m ~/ 60)}:${two(m % 60)}';
}
