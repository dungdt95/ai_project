import 'grocery_category.dart';

/// Dải ID thông báo: hẹn giờ nấu `1001–1999` (TimerController), hạn dùng `2001+`.
const int pantryNotificationIdBase = 2000;

/// Giờ nhắc hạn dùng (giờ địa phương), vào ngày trước hạn.
const int pantryReminderHour = 8;

/// Số ngày còn lại tính theo ngày lịch (hôm nay = 0, hôm qua = -1). null nếu không rõ hạn.
int? daysUntilExpiry(int? expiresAtMs, DateTime now) {
  if (expiresAtMs == null) return null;
  final exp = DateTime.fromMillisecondsSinceEpoch(expiresAtMs);
  final a = DateTime(exp.year, exp.month, exp.day);
  final b = DateTime(now.year, now.month, now.day);
  // Dùng ngày UTC để phép trừ không dính giờ mùa hè.
  return DateTime.utc(
    a.year,
    a.month,
    a.day,
  ).difference(DateTime.utc(b.year, b.month, b.day)).inDays;
}

enum ExpiryStatus { unknown, ok, soon, expired }

/// Hết hạn: ngày hạn đã qua; sắp hết: còn 0–2 ngày; còn lại bình thường.
ExpiryStatus expiryStatus(int? expiresAtMs, DateTime now) {
  final d = daysUntilExpiry(expiresAtMs, now);
  if (d == null) return ExpiryStatus.unknown;
  if (d < 0) return ExpiryStatus.expired;
  if (d <= 2) return ExpiryStatus.soon;
  return ExpiryStatus.ok;
}

/// Hạn dùng gợi ý (số ngày) theo nhóm; null = không đặt hạn.
int? defaultExpiryDays(GroceryCategory c) => switch (c) {
  GroceryCategory.thitCa => 2,
  GroceryCategory.rauCu => 4,
  GroceryCategory.suaDongLanh => 5,
  GroceryCategory.kho || GroceryCategory.khac => null,
};

/// Mốc 00:00 địa phương của ngày `now + days` (dạng lưu trong `expires_at_ms`).
int expiryMsFromDays(int days, DateTime now) =>
    DateTime(now.year, now.month, now.day + days).millisecondsSinceEpoch;

/// Chuẩn hoá một ngày người dùng chọn về 00:00 địa phương.
int expiryMsFromDate(DateTime d) =>
    DateTime(d.year, d.month, d.day).millisecondsSinceEpoch;

/// Thời điểm nhắc: 08:00 ngày trước hạn. null nếu không có hạn hoặc mốc đó
/// không còn ở tương lai (kể cả khi món chưa hết hạn).
DateTime? expiryNotificationTime(int? expiresAtMs, DateTime now) {
  if (expiresAtMs == null) return null;
  final exp = DateTime.fromMillisecondsSinceEpoch(expiresAtMs);
  final at = DateTime(exp.year, exp.month, exp.day - 1, pantryReminderHour);
  return at.isAfter(now) ? at : null;
}

/// Nhãn ngắn cho UI: "Hết hạn", "Hết hạn hôm nay", "Còn 2 ngày"…; null nếu không rõ hạn.
String? expiryLabel(int? expiresAtMs, DateTime now) {
  final d = daysUntilExpiry(expiresAtMs, now);
  if (d == null) return null;
  if (d < 0) return d == -1 ? 'Hết hạn hôm qua' : 'Hết hạn ${-d} ngày trước';
  if (d == 0) return 'Hạn dùng hôm nay';
  if (d == 1) return 'Còn 1 ngày';
  return 'Còn $d ngày';
}
