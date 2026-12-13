import 'package:flutter/material.dart';

import 'src/models/update_check_result.dart';
import 'src/models/update_config.dart';
import 'src/platform/app_updater_platform.dart';
import 'src/services/apk_downloader.dart';
import 'src/services/manifest_client.dart';
import 'src/services/update_coordinator.dart';
import 'src/ui/update_dialog.dart';

export 'src/models/release_info.dart';
export 'src/models/update_check_result.dart';
export 'src/models/update_config.dart';
export 'src/platform/app_updater_platform.dart';
export 'src/services/apk_downloader.dart';
export 'src/services/manifest_client.dart';
export 'src/services/update_coordinator.dart';
export 'src/services/update_policy.dart';
export 'src/services/update_state_store.dart';
export 'src/ui/update_dialog.dart';

/// Điểm vào chính cho cơ chế tự động cập nhật APK Android.
class AppUpdater {
  const AppUpdater._();

  /// Tạo [UpdateCoordinator] mặc định gắn với Android `MethodChannel`.
  static UpdateCoordinator createCoordinator(
    UpdateConfig config, {
    AppUpdaterPlatform? platform,
    ManifestClient? manifestClient,
    ApkDownloader? downloader,
    StateStoreFactory? stateStoreFactory,
    Clock? clock,
  }) {
    return UpdateCoordinator(
      config: config,
      platform: platform ?? MethodChannelAppUpdaterPlatform(),
      manifestClient: manifestClient,
      downloader: downloader,
      stateStoreFactory: stateStoreFactory,
      clock: clock,
    );
  }

  /// Kiểm tra bản cập nhật và hiển thị hộp thoại khi phù hợp.
  ///
  /// - Khi [manual] = `false` (mặc định, gọi lúc mở app): tự dọn cache APK cũ,
  ///   chỉ mở hộp thoại khi có `softUpdate` hoặc `forceUpdate`, im lặng khi lỗi mạng.
  /// - Khi [manual] = `true` (người dùng chủ động bấm "Kiểm tra cập nhật"):
  ///   hiển thị phản hồi rõ ràng nếu đã mới nhất hoặc mất kết nối mạng.
  static Future<UpdateCheckResult> checkAndPrompt(
    BuildContext context, {
    required UpdateConfig config,
    bool manual = false,
    UpdateCoordinator? coordinator,
  }) async {
    final effectiveCoordinator = coordinator ?? createCoordinator(config);

    if (!manual) {
      await effectiveCoordinator.cleanupCache();
    }

    final result = await effectiveCoordinator.checkForUpdate(manual: manual);
    if (!context.mounted) {
      return result;
    }

    if (result.hasUpdate && result.release != null) {
      await showDialog<bool>(
        context: context,
        barrierDismissible: !result.isForceUpdate,
        builder: (_) => UpdateDialog(
          coordinator: effectiveCoordinator,
          result: result,
        ),
      );
      return result;
    }

    if (manual) {
      await _showManualFeedback(context, result);
    }

    return result;
  }

  static Future<void> _showManualFeedback(
    BuildContext context,
    UpdateCheckResult result,
  ) async {
    final String message;
    switch (result.status) {
      case UpdateStatus.upToDate:
        final versionText = result.currentVersion.isNotEmpty
            ? ' (v${result.currentVersion})'
            : '';
        message = 'Bạn đang dùng phiên bản mới nhất$versionText.';
      case UpdateStatus.unsupportedPlatform:
        message = 'Tính năng tự cập nhật chỉ hỗ trợ trên thiết bị Android.';
      case UpdateStatus.error:
        message = result.errorMessage ??
            'Không thể kiểm tra cập nhật. Vui lòng kiểm tra kết nối mạng.';
      case UpdateStatus.softUpdate:
      case UpdateStatus.forceUpdate:
      case UpdateStatus.skipped:
      case UpdateStatus.throttled:
        return;
    }

    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger != null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Kiểm tra cập nhật'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }
}
