// Quyết định khóa app (thuần Dart, không import Flutter/plugin). Có unit test.

/// Ở nền quá thời gian này thì khi quay lại phải xác thực lại.
const Duration kAppLockGrace = Duration(minutes: 1);

/// Kết quả một lần xác thực.
enum AuthResult {
  /// Xác thực đúng.
  success,

  /// Người dùng hủy / sai / hết giờ: vẫn khóa, cho thử lại.
  cancelled,

  /// Lỗi của hệ thống (máy không còn khóa màn hình, lỗi thiết bị...): KHÔNG
  /// được khóa cứng người dùng -> cho vào app và tắt khóa.
  systemError,
}

/// Có phải khóa khi mở app lần đầu (khởi động nguội) không.
bool shouldLockOnStart({required bool enabled}) => enabled;

/// Có phải khóa khi app quay lại từ nền không.
/// [backgroundedAt] là lúc app rời foreground (null = chưa từng rời).
bool shouldLockOnResume({
  required bool enabled,
  required bool alreadyLocked,
  required DateTime? backgroundedAt,
  required DateTime now,
  Duration grace = kAppLockGrace,
}) {
  if (!enabled) return false;
  if (alreadyLocked) return true;
  if (backgroundedAt == null) return false;
  return now.difference(backgroundedAt) > grace;
}

/// Sau một lần xác thực: trạng thái khóa mới và có phải tắt tính năng khóa
/// không.
({bool locked, bool disableLock}) afterAuth(AuthResult r) {
  switch (r) {
    case AuthResult.success:
      return (locked: false, disableLock: false);
    case AuthResult.cancelled:
      return (locked: true, disableLock: false);
    case AuthResult.systemError:
      return (locked: false, disableLock: true);
  }
}
