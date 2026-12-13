import 'dart:io';

import 'package:app_updater/app_updater.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeUiPlatform implements AppUpdaterPlatform {
  _FakeUiPlatform({
    this.isSupported = true,
    this.canInstall = true,
    this.installResult = true,
    required this.appInfo,
  });

  @override
  final bool isSupported;
  bool canInstall;
  bool installResult;
  final AppRuntimeInfo appInfo;
  int openSettingsCalls = 0;
  int installCalls = 0;

  @override
  Future<AppRuntimeInfo> getAppInfo() async => appInfo;

  @override
  Future<bool> canInstallPackages() async => canInstall;

  @override
  Future<bool> openInstallPermissionSettings() async {
    openSettingsCalls++;
    return true;
  }

  @override
  Future<bool> installApk(String filePath) async {
    installCalls++;
    return installResult;
  }
}

class _FakeManifestClient implements ManifestClient {
  _FakeManifestClient(this.handler);
  final Future<ReleaseInfo> Function() handler;

  @override
  Future<ReleaseInfo> fetchRelease({
    required String manifestUrl,
    required String appId,
    required Duration timeout,
  }) =>
      handler();
}

class _FakeApkDownloader implements ApkDownloader {
  _FakeApkDownloader(this.handler);
  final Future<File> Function(
    ReleaseInfo release,
    Directory cacheRootDir,
    DownloadCancelToken? cancelToken,
    void Function(DownloadProgress progress)? onProgress,
  ) handler;

  @override
  Future<File> downloadAndVerify({
    required ReleaseInfo release,
    required Directory cacheRootDir,
    required Duration timeout,
    DownloadCancelToken? cancelToken,
    void Function(DownloadProgress progress)? onProgress,
  }) =>
      handler(release, cacheRootDir, cancelToken, onProgress);
}

class _InMemoryStateStore implements UpdateStateStore {
  DateTime? lastCheckAt;
  int? skippedBuild;

  @override
  Future<void> clearSkippedBuild() async {
    skippedBuild = null;
  }

  @override
  Future<UpdateState> read() async {
    return UpdateState(
      lastCheckAt: lastCheckAt,
      skippedBuild: skippedBuild,
    );
  }

  @override
  Future<void> saveLastCheck(DateTime timestamp) async {
    lastCheckAt = timestamp;
  }

  @override
  Future<void> saveSkippedBuild(int buildNumber) async {
    skippedBuild = buildNumber;
  }
}

void main() {
  ReleaseInfo makeRelease({int buildNumber = 5, int minBuildNumber = 2}) =>
      ReleaseInfo(
        appId: 'quanlychitieu',
        appName: 'Quản Lý Thu Chi',
        latestVersion: '2.0.0',
        buildNumber: buildNumber,
        minBuildNumber: minBuildNumber,
        changelog:
            List.generate(12, (i) => '- Mục thay đổi số ${i + 1}').join('\n'),
        publishedAt: null,
        apkUrl: 'https://example.com/app.apk',
        sha256:
            '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        sizeBytes: 10 * 1024 * 1024,
      );

  const config = UpdateConfig(
    appId: 'quanlychitieu',
    manifestUrl: 'https://example.com/manifest.json',
  );

  AppRuntimeInfo makeAppInfo({int versionCode = 3}) => AppRuntimeInfo(
        packageName: 'com.example.app',
        versionName: '1.0.0',
        versionCode: versionCode,
        cacheDir: '/tmp/app_updater_cache',
        filesDir: '/tmp/app_updater_files',
      );

  testWidgets(
      'soft update renders on 360x640 without overflow and supports skip',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final stateStore = _InMemoryStateStore();
    var cleanupCalls = 0;
    final platform = _FakeUiPlatform(appInfo: makeAppInfo(versionCode: 3));
    final coordinator = UpdateCoordinator(
      config: config,
      platform: platform,
      manifestClient: _FakeManifestClient(() async => makeRelease()),
      stateStoreFactory: (_) => stateStore,
      cacheCleaner: (_) async {
        cleanupCalls++;
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => AppUpdater.checkAndPrompt(
                context,
                config: config,
                manual: false,
                coordinator: coordinator,
              ),
              child: const Text('Check'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Check'));
    await tester.pumpAndSettle();

    expect(cleanupCalls, 1);
    expect(find.text('Có bản cập nhật mới'), findsOneWidget);
    expect(find.text('Cập nhật'), findsOneWidget);
    expect(find.text('Để sau'), findsOneWidget);
    expect(find.text('Bỏ qua bản này'), findsOneWidget);

    await tester.tap(find.text('Bỏ qua bản này'));
    await tester.pumpAndSettle();

    expect(find.text('Có bản cập nhật mới'), findsNothing);
    expect(stateStore.skippedBuild, 5);
  });

  testWidgets('force update shows only Cập nhật ngay and blocks PopScope',
      (tester) async {
    final stateStore = _InMemoryStateStore();
    final platform = _FakeUiPlatform(appInfo: makeAppInfo(versionCode: 1));
    final coordinator = UpdateCoordinator(
      config: config,
      platform: platform,
      manifestClient: _FakeManifestClient(
        () async => makeRelease(buildNumber: 5, minBuildNumber: 2),
      ),
      stateStoreFactory: (_) => stateStore,
      cacheCleaner: (_) async {},
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => AppUpdater.checkAndPrompt(
                context,
                config: config,
                coordinator: coordinator,
              ),
              child: const Text('Check'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Check'));
    await tester.pumpAndSettle();

    expect(find.text('Yêu cầu cập nhật bắt buộc'), findsOneWidget);
    expect(find.text('Cập nhật ngay'), findsOneWidget);
    expect(find.text('Để sau'), findsNothing);
    expect(find.text('Bỏ qua bản này'), findsNothing);

    final popScope = tester.widget<PopScope>(find.byType(PopScope));
    expect(popScope.canPop, isFalse);
  });

  testWidgets(
      'permission needed opens settings and resumes download when granted',
      (tester) async {
    final platform = _FakeUiPlatform(
      appInfo: makeAppInfo(versionCode: 3),
      canInstall: false,
    );
    final fakeApk = File('/tmp/app_updater_cache/app_updater/fake.apk');

    final downloader = _FakeApkDownloader(
      (release, cacheRootDir, cancelToken, onProgress) async {
        onProgress?.call(
          const DownloadProgress(receivedBytes: 512, totalBytes: 1024),
        );
        return fakeApk;
      },
    );

    final coordinator = UpdateCoordinator(
      config: config,
      platform: platform,
      manifestClient: _FakeManifestClient(() async => makeRelease()),
      downloader: downloader,
      stateStoreFactory: (_) => _InMemoryStateStore(),
      cacheCleaner: (_) async {},
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => AppUpdater.checkAndPrompt(
                context,
                config: config,
                manual: true,
                coordinator: coordinator,
              ),
              child: const Text('OpenDialog'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OpenDialog'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cập nhật'));
    await tester.pumpAndSettle();

    expect(find.text('Cần cấp quyền cài đặt'), findsOneWidget);
    await tester.tap(find.text('Mở Cài đặt'));
    await tester.pumpAndSettle();
    expect(platform.openSettingsCalls, 1);

    platform.canInstall = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(platform.installCalls, 1);
    expect(find.text('Cần cấp quyền cài đặt'), findsNothing);
  });

  testWidgets('download error shows retry button and retries cleanly',
      (tester) async {
    final platform = _FakeUiPlatform(appInfo: makeAppInfo(versionCode: 3));
    var fail = true;
    final fakeApk = File('/tmp/app_updater_cache/app_updater/ok.apk');

    final downloader = _FakeApkDownloader(
      (release, cacheRootDir, cancelToken, onProgress) async {
        if (fail) {
          throw const ApkDownloadException('Mất kết nối mạng');
        }
        return fakeApk;
      },
    );

    final coordinator = UpdateCoordinator(
      config: config,
      platform: platform,
      manifestClient: _FakeManifestClient(() async => makeRelease()),
      downloader: downloader,
      stateStoreFactory: (_) => _InMemoryStateStore(),
      cacheCleaner: (_) async {},
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UpdateDialog(
            coordinator: coordinator,
            result: UpdateCheckResult(
              status: UpdateStatus.softUpdate,
              release: makeRelease(),
              currentBuild: 3,
              currentVersion: '1.0.0',
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Cập nhật'));
    await tester.pumpAndSettle();

    expect(find.text('Cập nhật không thành công'), findsOneWidget);
    expect(find.text('Mất kết nối mạng'), findsOneWidget);
    expect(find.text('Thử lại'), findsOneWidget);

    fail = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();

    expect(platform.installCalls, 1);
  });

  testWidgets('manual vs auto checkAndPrompt feedback on upToDate and error',
      (tester) async {
    final platform = _FakeUiPlatform(appInfo: makeAppInfo(versionCode: 5));
    var shouldError = false;
    final coordinator = UpdateCoordinator(
      config: config,
      platform: platform,
      manifestClient: _FakeManifestClient(() async {
        if (shouldError) {
          throw const ManifestFetchException('Không thể kết nối máy chủ.');
        }
        return makeRelease(buildNumber: 5);
      }),
      stateStoreFactory: (_) => _InMemoryStateStore(),
      cacheCleaner: (_) async {},
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                ElevatedButton(
                  onPressed: () => AppUpdater.checkAndPrompt(
                    context,
                    config: config,
                    manual: true,
                    coordinator: coordinator,
                  ),
                  child: const Text('Manual'),
                ),
                ElevatedButton(
                  onPressed: () => AppUpdater.checkAndPrompt(
                    context,
                    config: config,
                    manual: false,
                    coordinator: coordinator,
                  ),
                  child: const Text('Auto'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Manual'));
    await tester.pumpAndSettle();
    expect(
      find.text('Bạn đang dùng phiên bản mới nhất (v1.0.0).'),
      findsOneWidget,
    );

    shouldError = true;
    await tester.tap(find.text('Auto'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);

    await tester.tap(find.text('Manual'));
    await tester.pumpAndSettle();
    expect(find.text('Không thể kết nối máy chủ.'), findsOneWidget);
  });

  testWidgets(
      'installApk returning false transitions to error and manual unsupportedPlatform shows feedback',
      (tester) async {
    final platform = _FakeUiPlatform(
      appInfo: makeAppInfo(versionCode: 3),
      installResult: false,
    );
    final fakeApk = File('/tmp/app_updater_cache/app_updater/fail.apk');

    final coordinator = UpdateCoordinator(
      config: config,
      platform: platform,
      manifestClient: _FakeManifestClient(() async => makeRelease()),
      downloader: _FakeApkDownloader(
        (release, cacheRootDir, cancelToken, onProgress) async => fakeApk,
      ),
      stateStoreFactory: (_) => _InMemoryStateStore(),
      cacheCleaner: (_) async {},
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UpdateDialog(
            coordinator: coordinator,
            result: UpdateCheckResult(
              status: UpdateStatus.softUpdate,
              release: makeRelease(),
              currentBuild: 3,
              currentVersion: '1.0.0',
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Cập nhật'));
    await tester.pumpAndSettle();
    expect(
      find.text('Không thể mở trình cài đặt APK. Vui lòng thử lại.'),
      findsOneWidget,
    );

    final unsupportedPlatform = _FakeUiPlatform(
      isSupported: false,
      appInfo: makeAppInfo(versionCode: 3),
    );
    final unsupportedCoordinator = UpdateCoordinator(
      config: config,
      platform: unsupportedPlatform,
      stateStoreFactory: (_) => _InMemoryStateStore(),
      cacheCleaner: (_) async {},
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => AppUpdater.checkAndPrompt(
                context,
                config: config,
                manual: true,
                coordinator: unsupportedCoordinator,
              ),
              child: const Text('CheckUnsupported'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('CheckUnsupported'));
    await tester.pumpAndSettle();
    expect(
      find.text('Tính năng tự cập nhật chỉ hỗ trợ trên thiết bị Android.'),
      findsOneWidget,
    );
  });
}
