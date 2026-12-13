import 'release_info.dart';

/// Trạng thái kết quả sau khi kiểm tra cập nhật.
enum UpdateStatus {
  upToDate,
  softUpdate,
  forceUpdate,
  skipped,
  throttled,
  unsupportedPlatform,
  error,
}

/// Kết quả trả về của quá trình kiểm tra phiên bản mới.
class UpdateCheckResult {
  const UpdateCheckResult({
    required this.status,
    this.release,
    this.currentBuild = 0,
    this.currentVersion = '',
    this.errorMessage,
  });

  final UpdateStatus status;
  final ReleaseInfo? release;
  final int currentBuild;
  final String currentVersion;
  final String? errorMessage;

  bool get hasUpdate =>
      status == UpdateStatus.softUpdate || status == UpdateStatus.forceUpdate;

  bool get isForceUpdate => status == UpdateStatus.forceUpdate;
}

/// Tiến trình tải xuống tệp APK.
class DownloadProgress {
  const DownloadProgress({
    required this.receivedBytes,
    required this.totalBytes,
  });

  final int receivedBytes;
  final int totalBytes;

  /// Tỷ lệ hoàn thành trong khoảng `0.0..1.0`, hoặc `null` nếu chưa rõ tổng dung lượng.
  double? get fraction {
    if (totalBytes <= 0) {
      return null;
    }
    return (receivedBytes / totalBytes).clamp(0.0, 1.0);
  }

  /// Phần trăm hoàn thành trong khoảng `0..100`, hoặc `null` nếu chưa rõ tổng dung lượng.
  int? get percent {
    final value = fraction;
    if (value == null) {
      return null;
    }
    return (value * 100).round();
  }
}
