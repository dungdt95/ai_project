import '../models/release_info.dart';
import '../models/update_check_result.dart';

/// Kiểm tra xem lượt tự động kiểm tra cập nhật có đang trong thời gian chờ hay không.
bool isCheckThrottled({
  required bool manual,
  required DateTime? lastCheckAt,
  required Duration checkInterval,
  required DateTime now,
}) {
  if (manual || lastCheckAt == null || checkInterval <= Duration.zero) {
    return false;
  }
  final elapsed = now.difference(lastCheckAt);
  if (elapsed.isNegative) {
    return false;
  }
  return elapsed < checkInterval;
}

/// Bỏ phần offset ABI mà Flutter cộng vào `versionCode` khi build `--split-per-abi`
/// (armeabi-v7a +1000, arm64-v8a +2000, x86_64 +4000) để so sánh đúng với
/// `build_number` trong manifest (vốn là số build gốc trong pubspec).
///
/// Chỉ chuẩn hóa khi manifest dùng số build nhỏ (< 1000) để tránh cắt nhầm các
/// app đánh số build lớn (vd. dạng ngày `20261211`).
int normalizeBuildNumber(int rawBuild, {required int manifestBuild}) {
  if (manifestBuild <= 0 || manifestBuild >= 1000) {
    return rawBuild;
  }
  if (rawBuild < 1000 || rawBuild >= 5000) {
    return rawBuild;
  }
  final prefix = rawBuild ~/ 1000;
  final remainder = rawBuild % 1000;
  if (prefix >= 1 && prefix <= 4 && remainder > 0) {
    return remainder;
  }
  return rawBuild;
}

/// Đánh giá trạng thái cập nhật dựa trên build hiện tại, cấu hình và lịch sử kiểm tra.
UpdateCheckResult evaluateUpdate({
  required int currentBuild,
  required String currentVersion,
  ReleaseInfo? release,
  required bool manual,
  DateTime? lastCheckAt,
  required Duration checkInterval,
  int? skippedBuild,
  required DateTime now,
}) {
  if (isCheckThrottled(
    manual: manual,
    lastCheckAt: lastCheckAt,
    checkInterval: checkInterval,
    now: now,
  )) {
    return UpdateCheckResult(
      status: UpdateStatus.throttled,
      release: release,
      currentBuild: currentBuild,
      currentVersion: currentVersion,
    );
  }

  if (release != null) {
    currentBuild = normalizeBuildNumber(
      currentBuild,
      manifestBuild: release.buildNumber,
    );
  }

  if (release == null || currentBuild >= release.buildNumber) {
    return UpdateCheckResult(
      status: UpdateStatus.upToDate,
      release: release,
      currentBuild: currentBuild,
      currentVersion: currentVersion,
    );
  }

  if (currentBuild < release.minBuildNumber) {
    return UpdateCheckResult(
      status: UpdateStatus.forceUpdate,
      release: release,
      currentBuild: currentBuild,
      currentVersion: currentVersion,
    );
  }

  if (!manual && skippedBuild != null && skippedBuild >= release.buildNumber) {
    return UpdateCheckResult(
      status: UpdateStatus.skipped,
      release: release,
      currentBuild: currentBuild,
      currentVersion: currentVersion,
    );
  }

  return UpdateCheckResult(
    status: UpdateStatus.softUpdate,
    release: release,
    currentBuild: currentBuild,
    currentVersion: currentVersion,
  );
}
