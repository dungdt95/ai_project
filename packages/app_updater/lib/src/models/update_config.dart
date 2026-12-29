/// Cấu hình cho quá trình kiểm tra và tải bản cập nhật ứng dụng.
class UpdateConfig {
  const UpdateConfig({
    required this.appId,
    required this.manifestUrl,
    this.checkInterval = const Duration(hours: 6),
    this.requestTimeout = const Duration(seconds: 8),
    this.downloadTimeout = const Duration(minutes: 5),
  });

  /// Mã định danh ứng dụng trong `manifest.json` (khớp `tools/apps_registry.json`).
  final String appId;

  /// Đường dẫn URL tới tệp `manifest.json`.
  final String manifestUrl;

  /// Khoảng thời gian tối thiểu giữa các lần tự động kiểm tra cập nhật.
  final Duration checkInterval;

  /// Thời gian chờ tối đa khi tải `manifest.json`.
  final Duration requestTimeout;

  /// Thời gian chờ tối đa khi tải tệp APK.
  final Duration downloadTimeout;
}
