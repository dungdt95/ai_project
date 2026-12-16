import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../models/release_info.dart';
import '../models/update_check_result.dart';
import '../services/apk_downloader.dart';
import '../services/update_coordinator.dart';

enum _UpdateDialogStage {
  available,
  permissionNeeded,
  downloading,
  verifyingOrInstalling,
  error,
}

/// Hộp thoại hiển thị thông tin bản cập nhật, xin quyền cài đặt và tải APK.
class UpdateDialog extends StatefulWidget {
  const UpdateDialog({
    super.key,
    required this.coordinator,
    required this.result,
  });

  final UpdateCoordinator coordinator;
  final UpdateCheckResult result;

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog>
    with WidgetsBindingObserver {
  _UpdateDialogStage _stage = _UpdateDialogStage.available;
  DownloadProgress? _progress;
  DownloadCancelToken? _cancelToken;
  String? _errorMessage;
  bool _isCheckingPermission = false;

  ReleaseInfo? get _release => widget.result.release;
  bool get _isForceUpdate => widget.result.isForceUpdate;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelToken?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _stage == _UpdateDialogStage.permissionNeeded &&
        !_isCheckingPermission) {
      unawaited(_recheckPermissionAndContinue());
    }
  }

  Future<void> _recheckPermissionAndContinue() async {
    _isCheckingPermission = true;
    try {
      final allowed = await widget.coordinator.canInstallPackages();
      if (!mounted) {
        return;
      }
      if (allowed) {
        await _downloadAndInstall();
      }
    } catch (e) {
      debugPrint('app_updater: Lỗi kiểm tra lại quyền cài đặt: $e');
    } finally {
      _isCheckingPermission = false;
    }
  }

  Future<void> _startUpdateFlow() async {
    final release = _release;
    if (release == null) {
      return;
    }

    try {
      final canInstall = await widget.coordinator.canInstallPackages();
      if (!mounted) {
        return;
      }
      if (!canInstall) {
        setState(() {
          _stage = _UpdateDialogStage.permissionNeeded;
          _errorMessage = null;
        });
        return;
      }
      await _downloadAndInstall();
    } catch (e) {
      debugPrint('app_updater: Lỗi khởi chạy cập nhật: $e');
      if (!mounted) {
        return;
      }
      setState(() {
        _stage = _UpdateDialogStage.error;
        _errorMessage = 'Không thể kiểm tra quyền cài đặt ứng dụng.';
      });
    }
  }

  Future<void> _openSettingsForPermission() async {
    try {
      final opened = await widget.coordinator.openInstallPermissionSettings();
      if (!mounted) {
        return;
      }
      if (!opened) {
        final allowed = await widget.coordinator.canInstallPackages();
        if (!mounted) {
          return;
        }
        if (allowed) {
          await _downloadAndInstall();
          return;
        }
        setState(() {
          _stage = _UpdateDialogStage.error;
          _errorMessage =
              'Không thể mở trang Cài đặt cấp quyền cài đặt ứng dụng.';
        });
      }
    } catch (e) {
      debugPrint('app_updater: Lỗi mở Cài đặt quyền cài đặt: $e');
      if (!mounted) {
        return;
      }
      setState(() {
        _stage = _UpdateDialogStage.error;
        _errorMessage =
            'Không thể mở trang Cài đặt cấp quyền cài đặt ứng dụng.';
      });
    }
  }

  Future<void> _downloadAndInstall() async {
    final release = _release;
    if (release == null) {
      return;
    }

    _cancelToken?.cancel();
    final cancelToken = DownloadCancelToken();
    _cancelToken = cancelToken;

    setState(() {
      _stage = _UpdateDialogStage.downloading;
      _progress = DownloadProgress(
        receivedBytes: 0,
        totalBytes: release.sizeBytes,
      );
      _errorMessage = null;
    });

    try {
      final apkFile = await widget.coordinator.downloadApk(
        release,
        cancelToken: cancelToken,
        onProgress: (progress) {
          if (!mounted || cancelToken.isCancelled) {
            return;
          }
          setState(() {
            _progress = progress;
          });
        },
      );

      if (!mounted || cancelToken.isCancelled) {
        return;
      }

      setState(() {
        _stage = _UpdateDialogStage.verifyingOrInstalling;
      });

      final launched = await widget.coordinator.installApk(apkFile.path);
      if (!mounted) {
        return;
      }

      if (launched) {
        if (_isForceUpdate || !Navigator.of(context).canPop()) {
          setState(() {
            _stage = _UpdateDialogStage.available;
          });
        } else {
          Navigator.of(context).pop(true);
        }
      } else {
        setState(() {
          _stage = _UpdateDialogStage.error;
          _errorMessage = 'Không thể mở trình cài đặt APK. Vui lòng thử lại.';
        });
      }
    } on DownloadCancelledException {
      if (!mounted) {
        return;
      }
      if (_isForceUpdate) {
        setState(() {
          _stage = _UpdateDialogStage.available;
          _progress = null;
        });
      } else {
        Navigator.of(context).pop(false);
      }
    } on ApkDownloadException catch (e) {
      debugPrint('app_updater: Lỗi tải APK: $e (${e.cause})');
      if (!mounted) {
        return;
      }
      setState(() {
        _stage = _UpdateDialogStage.error;
        _errorMessage = e.message;
      });
    } on SocketException catch (e) {
      debugPrint('app_updater: Lỗi mạng khi tải APK: $e');
      if (!mounted) {
        return;
      }
      setState(() {
        _stage = _UpdateDialogStage.error;
        _errorMessage = 'Mất kết nối mạng trong khi tải bản cập nhật.';
      });
    } catch (e) {
      debugPrint('app_updater: Lỗi không xác định khi cập nhật: $e');
      if (!mounted) {
        return;
      }
      setState(() {
        _stage = _UpdateDialogStage.error;
        _errorMessage = 'Đã xảy ra lỗi khi tải bản cập nhật. Vui lòng thử lại.';
      });
    }
  }

  void _cancelDownload() {
    _cancelToken?.cancel();
  }

  Future<void> _skipVersion() async {
    final release = _release;
    if (release != null) {
      try {
        await widget.coordinator.skipVersion(release.buildNumber);
      } catch (e) {
        debugPrint('app_updater: Không thể lưu bỏ qua phiên bản: $e');
      }
    }
    if (!mounted) {
      return;
    }
    Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return PopScope(
      canPop: !_isForceUpdate &&
          _stage != _UpdateDialogStage.downloading &&
          _stage != _UpdateDialogStage.verifyingOrInstalling,
      child: AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
        contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        title: _buildTitle(colorScheme, textTheme),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: SingleChildScrollView(
            child: _buildBody(context, colorScheme, textTheme),
          ),
        ),
        actions: _buildActions(colorScheme),
      ),
    );
  }

  Widget _buildTitle(ColorScheme colorScheme, TextTheme textTheme) {
    final release = _release;
    final IconData icon;
    final Color iconColor;
    final String heading;

    switch (_stage) {
      case _UpdateDialogStage.available:
        icon = Icons.system_update_rounded;
        iconColor = _isForceUpdate ? colorScheme.error : colorScheme.primary;
        heading = _isForceUpdate
            ? 'Yêu cầu cập nhật bắt buộc'
            : 'Có bản cập nhật mới';
      case _UpdateDialogStage.permissionNeeded:
        icon = Icons.security_update_warning_rounded;
        iconColor = colorScheme.tertiary;
        heading = 'Cần cấp quyền cài đặt';
      case _UpdateDialogStage.downloading:
        icon = Icons.downloading_rounded;
        iconColor = colorScheme.primary;
        heading = 'Đang tải bản cập nhật';
      case _UpdateDialogStage.verifyingOrInstalling:
        icon = Icons.verified_user_rounded;
        iconColor = colorScheme.primary;
        heading = 'Đang chuẩn bị cài đặt';
      case _UpdateDialogStage.error:
        icon = Icons.error_outline_rounded;
        iconColor = colorScheme.error;
        heading = 'Cập nhật không thành công';
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: iconColor, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                heading,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (release != null) ...[
                const SizedBox(height: 2),
                Text(
                  release.appName,
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBody(
    BuildContext context,
    ColorScheme colorScheme,
    TextTheme textTheme,
  ) {
    final release = _release;

    switch (_stage) {
      case _UpdateDialogStage.available:
        if (release == null) {
          return const SizedBox.shrink();
        }
        final currentVer = widget.result.currentVersion.isNotEmpty
            ? 'v${widget.result.currentVersion}'
            : 'b${widget.result.currentBuild}';
        final newVer = 'v${release.latestVersion} (${release.buildNumber})';
        final changelogText = release.changelog.trim().isNotEmpty
            ? release.changelog.trim()
            : 'Cải thiện hiệu năng và sửa lỗi.';
        final maxDialogHeight = MediaQuery.sizeOf(context).height * 0.24;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$currentVer → $newVer',
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  if (release.sizeBytes > 0) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Dung lượng: ${_formatMb(release.sizeBytes)} MB',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Nội dung thay đổi:',
              style: textTheme.labelLarge?.copyWith(
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: maxDialogHeight.clamp(80.0, 160.0),
              ),
              child: Scrollbar(
                child: SingleChildScrollView(
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: colorScheme.outlineVariant,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      changelogText,
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );

      case _UpdateDialogStage.permissionNeeded:
        return Text(
          'Để cài đặt bản cập nhật mới, vui lòng bật quyền '
          '"Cho phép từ nguồn này" trong Cài đặt cho ứng dụng rồi quay lại đây.',
          style: textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
            height: 1.4,
          ),
        );

      case _UpdateDialogStage.downloading:
        final progress = _progress;
        final fraction = progress?.fraction;
        final percent = progress?.percent;
        final received = progress?.receivedBytes ?? 0;
        final total = progress?.totalBytes ?? 0;
        final sizeText = total > 0
            ? '${_formatMb(received)} / ${_formatMb(total)} MB'
            : '${_formatMb(received)} MB';

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 8,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  percent != null ? '$percent%' : 'Đang tải...',
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.primary,
                  ),
                ),
                Text(
                  sizeText,
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        );

      case _UpdateDialogStage.verifyingOrInstalling:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const LinearProgressIndicator(),
            const SizedBox(height: 12),
            Text(
              'Đang xác minh tính toàn vẹn SHA-256 và mở trình cài đặt...',
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        );

      case _UpdateDialogStage.error:
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colorScheme.errorContainer.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            _errorMessage ??
                'Không thể hoàn tất quá trình cập nhật. Vui lòng thử lại.',
            style: textTheme.bodyMedium?.copyWith(
              color: colorScheme.onErrorContainer,
              height: 1.4,
            ),
          ),
        );
    }
  }

  List<Widget> _buildActions(ColorScheme colorScheme) {
    switch (_stage) {
      case _UpdateDialogStage.available:
        if (_isForceUpdate) {
          return [
            FilledButton(
              onPressed: _startUpdateFlow,
              child: const Text('Cập nhật ngay'),
            ),
          ];
        }
        return [
          TextButton(
            onPressed: _skipVersion,
            child: Text(
              'Bỏ qua bản này',
              style: TextStyle(color: colorScheme.onSurfaceVariant),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Để sau'),
          ),
          FilledButton(
            onPressed: _startUpdateFlow,
            child: const Text('Cập nhật'),
          ),
        ];

      case _UpdateDialogStage.permissionNeeded:
        return [
          if (!_isForceUpdate)
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Để sau'),
            ),
          FilledButton(
            onPressed: _openSettingsForPermission,
            child: const Text('Mở Cài đặt'),
          ),
        ];

      case _UpdateDialogStage.downloading:
        return [
          TextButton(
            onPressed: _cancelDownload,
            child: const Text('Hủy'),
          ),
        ];

      case _UpdateDialogStage.verifyingOrInstalling:
        return const [];

      case _UpdateDialogStage.error:
        return [
          if (!_isForceUpdate)
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Đóng'),
            ),
          FilledButton(
            onPressed: _startUpdateFlow,
            child: const Text('Thử lại'),
          ),
        ];
    }
  }

  String _formatMb(int bytes) {
    final mb = bytes / (1024 * 1024);
    return mb.toStringAsFixed(1);
  }
}
