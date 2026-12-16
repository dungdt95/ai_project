import 'dart:io';

import '../models/release_info.dart';
import '../models/update_check_result.dart';
import '../models/update_config.dart';
import '../platform/app_updater_platform_interface.dart';
import 'apk_downloader.dart';
import 'manifest_client.dart';
import 'update_policy.dart';
import 'update_state_store.dart';

/// Hàm cung cấp thời gian hiện tại (hỗ trợ giả lập trong test).
typedef Clock = DateTime Function();

/// Factory tạo [UpdateStateStore] từ `filesDir`.
typedef StateStoreFactory = UpdateStateStore Function(Directory filesDir);

/// Hàm dọn dẹp các tệp APK cũ trong thư mục cache cập nhật.
typedef CacheCleaner = Future<void> Function(Directory updatesDir);

/// Điều phối toàn bộ quy trình kiểm tra, tải, xác minh và cài đặt bản cập nhật.
class UpdateCoordinator {
  UpdateCoordinator({
    required this.config,
    required AppUpdaterPlatform platform,
    ManifestClient? manifestClient,
    ApkDownloader? downloader,
    StateStoreFactory? stateStoreFactory,
    CacheCleaner? cacheCleaner,
    Clock? clock,
  })  : _platform = platform,
        _manifestClient = manifestClient ?? HttpManifestClient(),
        _downloader = downloader ?? HttpApkDownloader(),
        _stateStoreFactory =
            stateStoreFactory ?? ((dir) => FileUpdateStateStore(dir)),
        _cacheCleaner = cacheCleaner ?? cleanupOldApks,
        _clock = clock ?? DateTime.now;

  final UpdateConfig config;
  final AppUpdaterPlatform _platform;
  final ManifestClient _manifestClient;
  final ApkDownloader _downloader;
  final StateStoreFactory _stateStoreFactory;
  final CacheCleaner _cacheCleaner;
  final Clock _clock;

  /// Kiểm tra phiên bản mới từ manifest từ xa.
  Future<UpdateCheckResult> checkForUpdate({bool manual = false}) async {
    if (!_platform.isSupported) {
      return const UpdateCheckResult(
        status: UpdateStatus.unsupportedPlatform,
      );
    }

    var currentBuild = 0;
    var currentVersion = '';

    try {
      final appInfo = await _platform.getAppInfo();
      currentBuild = appInfo.versionCode;
      currentVersion = appInfo.versionName;

      final store = _stateStoreFactory(Directory(appInfo.filesDir));
      final state = await store.read();
      final now = _clock();

      if (isCheckThrottled(
        manual: manual,
        lastCheckAt: state.lastCheckAt,
        checkInterval: config.checkInterval,
        now: now,
      )) {
        return UpdateCheckResult(
          status: UpdateStatus.throttled,
          currentBuild: currentBuild,
          currentVersion: currentVersion,
        );
      }

      final fetched = await _manifestClient.fetchRelease(
        manifestUrl: config.manifestUrl,
        appId: config.appId,
        timeout: config.requestTimeout,
      );
      // Chọn APK nhẹ đúng kiến trúc CPU của máy (arm64-v8a / armeabi-v7a).
      final release = fetched.resolveForAbis(appInfo.supportedAbis);

      await store.saveLastCheck(now);

      return evaluateUpdate(
        currentBuild: currentBuild,
        currentVersion: currentVersion,
        release: release,
        manual: manual,
        lastCheckAt: null,
        checkInterval: config.checkInterval,
        skippedBuild: state.skippedBuild,
        now: now,
      );
    } on ManifestFetchException catch (e) {
      return UpdateCheckResult(
        status: UpdateStatus.error,
        currentBuild: currentBuild,
        currentVersion: currentVersion,
        errorMessage: e.message,
      );
    } catch (_) {
      return UpdateCheckResult(
        status: UpdateStatus.error,
        currentBuild: currentBuild,
        currentVersion: currentVersion,
        errorMessage: 'Không thể kiểm tra cập nhật lúc này.',
      );
    }
  }

  /// Tải xuống và xác minh SHA-256 cho tệp APK của [release].
  Future<File> downloadApk(
    ReleaseInfo release, {
    DownloadCancelToken? cancelToken,
    void Function(DownloadProgress progress)? onProgress,
  }) async {
    if (!_platform.isSupported) {
      throw UnsupportedError('Tính năng tự cập nhật chỉ hỗ trợ trên Android.');
    }
    final appInfo = await _platform.getAppInfo();
    return _downloader.downloadAndVerify(
      release: release,
      cacheRootDir: Directory(appInfo.cacheDir),
      timeout: config.downloadTimeout,
      cancelToken: cancelToken,
      onProgress: onProgress,
    );
  }

  /// Lưu phiên bản [buildNumber] vào danh sách bỏ qua cho các lần tự động kiểm tra.
  Future<void> skipVersion(int buildNumber) async {
    if (!_platform.isSupported) {
      return;
    }
    final appInfo = await _platform.getAppInfo();
    final store = _stateStoreFactory(Directory(appInfo.filesDir));
    await store.saveSkippedBuild(buildNumber);
  }

  Future<bool> canInstallPackages() => _platform.canInstallPackages();

  Future<bool> openInstallPermissionSettings() =>
      _platform.openInstallPermissionSettings();

  Future<bool> installApk(String filePath) => _platform.installApk(filePath);

  /// Dọn dẹp các tệp APK cũ hoặc tệp tải dở trong thư mục cache cập nhật.
  Future<void> cleanupCache() async {
    if (!_platform.isSupported) {
      return;
    }
    try {
      final appInfo = await _platform.getAppInfo();
      final updatesDir = Directory(
        '${appInfo.cacheDir}${Platform.pathSeparator}app_updater',
      );
      await _cacheCleaner(updatesDir);
    } catch (_) {
      // Dọn cache chạy nền không được làm gián đoạn luồng chính.
    }
  }
}
