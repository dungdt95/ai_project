import 'dart:io';

import 'package:app_updater/app_updater.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePlatform implements AppUpdaterPlatform {
  _FakePlatform({
    this.isSupported = true,
    required this.appInfo,
  });

  @override
  final bool isSupported;

  final AppRuntimeInfo appInfo;
  int getAppInfoCalls = 0;

  @override
  Future<AppRuntimeInfo> getAppInfo() async {
    getAppInfoCalls++;
    return appInfo;
  }

  @override
  Future<bool> canInstallPackages() async => true;

  @override
  Future<bool> openInstallPermissionSettings() async => true;

  @override
  Future<bool> installApk(String filePath) async => true;
}

class _FakeManifestClient implements ManifestClient {
  _FakeManifestClient(this.handler);

  final Future<ReleaseInfo> Function() handler;
  int fetchCalls = 0;

  @override
  Future<ReleaseInfo> fetchRelease({
    required String manifestUrl,
    required String appId,
    required Duration timeout,
  }) {
    fetchCalls++;
    return handler();
  }
}

void main() {
  late Directory cacheDir;
  late Directory filesDir;

  setUp(() async {
    cacheDir =
        await Directory.systemTemp.createTemp('app_updater_coord_cache_');
    filesDir =
        await Directory.systemTemp.createTemp('app_updater_coord_files_');
  });

  tearDown(() async {
    if (await cacheDir.exists()) {
      await cacheDir.delete(recursive: true);
    }
    if (await filesDir.exists()) {
      await filesDir.delete(recursive: true);
    }
  });

  UpdateConfig makeConfig() => const UpdateConfig(
        appId: 'quanlychitieu',
        manifestUrl: 'https://example.com/manifest.json',
      );

  AppRuntimeInfo makeAppInfo({int versionCode = 3}) => AppRuntimeInfo(
        packageName: 'com.example.app',
        versionName: '1.0.$versionCode',
        versionCode: versionCode,
        cacheDir: cacheDir.path,
        filesDir: filesDir.path,
      );

  ReleaseInfo makeRelease({int buildNumber = 5, int minBuildNumber = 2}) =>
      ReleaseInfo(
        appId: 'quanlychitieu',
        appName: 'Quản Lý Thu Chi',
        latestVersion: '1.0.$buildNumber',
        buildNumber: buildNumber,
        minBuildNumber: minBuildNumber,
        changelog: 'Cải tiến',
        publishedAt: null,
        apkUrl: 'https://example.com/app.apk',
        sha256:
            '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        sizeBytes: 2048,
      );

  test('returns unsupportedPlatform on non-Android without calling getAppInfo',
      () async {
    final platform = _FakePlatform(
      isSupported: false,
      appInfo: makeAppInfo(),
    );
    final manifestClient = _FakeManifestClient(() async => makeRelease());

    final coordinator = UpdateCoordinator(
      config: makeConfig(),
      platform: platform,
      manifestClient: manifestClient,
    );

    final result = await coordinator.checkForUpdate(manual: true);
    expect(result.status, UpdateStatus.unsupportedPlatform);
    expect(platform.getAppInfoCalls, 0);
    expect(manifestClient.fetchCalls, 0);
  });

  test('throttles auto check without hitting network', () async {
    var now = DateTime.utc(2026, 12, 11, 10, 0);
    final platform = _FakePlatform(appInfo: makeAppInfo(versionCode: 3));
    final manifestClient = _FakeManifestClient(() async => makeRelease());

    final coordinator = UpdateCoordinator(
      config: makeConfig(),
      platform: platform,
      manifestClient: manifestClient,
      clock: () => now,
    );

    final first = await coordinator.checkForUpdate(manual: false);
    expect(first.status, UpdateStatus.softUpdate);
    expect(manifestClient.fetchCalls, 1);

    now = now.add(const Duration(hours: 2));
    final second = await coordinator.checkForUpdate(manual: false);
    expect(second.status, UpdateStatus.throttled);
    expect(manifestClient.fetchCalls, 1);

    final manualResult = await coordinator.checkForUpdate(manual: true);
    expect(manualResult.status, UpdateStatus.softUpdate);
    expect(manifestClient.fetchCalls, 2);
  });

  test('does not save lastCheck when manifest fetch fails', () async {
    final now = DateTime.utc(2026, 12, 11, 10, 0);
    var shouldFail = true;
    final platform = _FakePlatform(appInfo: makeAppInfo(versionCode: 3));
    final manifestClient = _FakeManifestClient(() async {
      if (shouldFail) {
        throw const ManifestFetchException('Mất mạng');
      }
      return makeRelease();
    });

    final coordinator = UpdateCoordinator(
      config: makeConfig(),
      platform: platform,
      manifestClient: manifestClient,
      clock: () => now,
    );

    final errResult = await coordinator.checkForUpdate(manual: false);
    expect(errResult.status, UpdateStatus.error);
    expect(errResult.errorMessage, 'Mất mạng');

    shouldFail = false;
    final okResult = await coordinator.checkForUpdate(manual: false);
    expect(okResult.status, UpdateStatus.softUpdate);
  });

  test('skipVersion persists skipped build for auto checks', () async {
    var now = DateTime.utc(2026, 12, 11, 10, 0);
    final platform = _FakePlatform(appInfo: makeAppInfo(versionCode: 3));
    final manifestClient =
        _FakeManifestClient(() async => makeRelease(buildNumber: 5));

    final coordinator = UpdateCoordinator(
      config: makeConfig(),
      platform: platform,
      manifestClient: manifestClient,
      clock: () => now,
    );

    await coordinator.skipVersion(5);
    now = now.add(const Duration(hours: 7));

    final result = await coordinator.checkForUpdate(manual: false);
    expect(result.status, UpdateStatus.skipped);
  });

  test('cleanupCache removes stale APK files in cacheDir/app_updater',
      () async {
    final updatesDir =
        Directory('${cacheDir.path}${Platform.pathSeparator}app_updater');
    await updatesDir.create(recursive: true);
    final staleApk =
        File('${updatesDir.path}${Platform.pathSeparator}old-1.apk');
    await staleApk.writeAsString('apk');

    final coordinator = UpdateCoordinator(
      config: makeConfig(),
      platform: _FakePlatform(appInfo: makeAppInfo()),
    );

    await coordinator.cleanupCache();
    expect(await staleApk.exists(), isFalse);
  });
}
