import 'package:app_updater/app_updater.dart';
import 'package:flutter/material.dart';

import '../core/constants/app_info.dart';

/// Cấu hình kiểm tra cập nhật ứng dụng dùng chung.
const kAppUpdateConfig = UpdateConfig(
  appId: kUpdateAppId,
  manifestUrl: kUpdateManifestUrl,
);

/// Wrapper gọi plugin `app_updater` để tầng UI không phụ thuộc trực tiếp vào plugin/config.
class AppUpdateService {
  const AppUpdateService._();

  /// Kiểm tra bản cập nhật và hiển thị hộp thoại hoặc phản hồi phù hợp.
  ///
  /// - [manual] = `false`: chạy nền lúc mở app, bỏ qua lỗi mạng và tôn trọng khoảng giãn cách.
  /// - [manual] = `true`: người dùng chủ động bấm kiểm tra, luôn phản hồi kết quả.
  static Future<UpdateCheckResult> checkAndPrompt(
    BuildContext context, {
    bool manual = false,
    UpdateCoordinator? coordinator,
  }) {
    return AppUpdater.checkAndPrompt(
      context,
      config: kAppUpdateConfig,
      manual: manual,
      coordinator: coordinator,
    );
  }
}
