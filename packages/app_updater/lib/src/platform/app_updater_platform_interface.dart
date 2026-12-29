/// Thông tin runtime của ứng dụng Android hiện tại.
class AppRuntimeInfo {
  const AppRuntimeInfo({
    required this.packageName,
    required this.versionName,
    required this.versionCode,
    required this.cacheDir,
    required this.filesDir,
    this.supportedAbis = const <String>[],
  });

  final String packageName;
  final String versionName;
  final int versionCode;
  final String cacheDir;
  final String filesDir;
  final List<String> supportedAbis;
}

/// Giao diện giao tiếp với nền tảng gốc (Android) cho cơ chế cập nhật APK.
abstract class AppUpdaterPlatform {
  /// `true` nếu nền tảng hiện tại hỗ trợ tự cập nhật APK (chỉ Android).
  bool get isSupported;

  /// Lấy thông tin phiên bản và thư mục lưu trữ của ứng dụng đang chạy.
  Future<AppRuntimeInfo> getAppInfo();

  /// Kiểm tra ứng dụng đã được cấp quyền cài đặt từ nguồn không xác định hay chưa.
  Future<bool> canInstallPackages();

  /// Mở màn hình Cài đặt cấp quyền cài đặt ứng dụng cho gói hiện tại.
  Future<bool> openInstallPermissionSettings();

  /// Mở trình cài đặt gói của hệ thống cho tệp APK tại [filePath].
  Future<bool> installApk(String filePath);
}
