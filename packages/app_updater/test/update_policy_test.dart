import 'package:app_updater/app_updater.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 11, 12, 0);

  ReleaseInfo makeRelease({
    int buildNumber = 5,
    int minBuildNumber = 2,
  }) {
    return ReleaseInfo(
      appId: 'quanlychitieu',
      appName: 'Quản Lý Thu Chi',
      latestVersion: '1.0.$buildNumber',
      buildNumber: buildNumber,
      minBuildNumber: minBuildNumber,
      changelog: 'Cập nhật mới',
      publishedAt: now,
      apkUrl: 'https://example.com/app.apk',
      sha256:
          '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
      sizeBytes: 1024,
    );
  }

  group('evaluateUpdate', () {
    test('returns throttled on background check within interval', () {
      final result = evaluateUpdate(
        currentBuild: 1,
        currentVersion: '1.0.0',
        release: makeRelease(),
        manual: false,
        lastCheckAt: now.subtract(const Duration(hours: 2)),
        checkInterval: const Duration(hours: 6),
        now: now,
      );

      expect(result.status, UpdateStatus.throttled);
    });

    test('bypasses throttle when manual is true', () {
      final result = evaluateUpdate(
        currentBuild: 3,
        currentVersion: '1.0.3',
        release: makeRelease(buildNumber: 5, minBuildNumber: 2),
        manual: true,
        lastCheckAt: now.subtract(const Duration(minutes: 5)),
        checkInterval: const Duration(hours: 6),
        now: now,
      );

      expect(result.status, UpdateStatus.softUpdate);
    });

    test('does not throttle when device clock moved backwards', () {
      final throttled = isCheckThrottled(
        manual: false,
        lastCheckAt: now.add(const Duration(hours: 1)),
        checkInterval: const Duration(hours: 6),
        now: now,
      );

      expect(throttled, isFalse);
    });

    test('returns upToDate when currentBuild >= release.buildNumber', () {
      final equal = evaluateUpdate(
        currentBuild: 5,
        currentVersion: '1.0.5',
        release: makeRelease(buildNumber: 5),
        manual: true,
        checkInterval: const Duration(hours: 6),
        now: now,
      );
      final newer = evaluateUpdate(
        currentBuild: 6,
        currentVersion: '1.0.6',
        release: makeRelease(buildNumber: 5),
        manual: false,
        checkInterval: const Duration(hours: 6),
        now: now,
      );

      expect(equal.status, UpdateStatus.upToDate);
      expect(newer.status, UpdateStatus.upToDate);
    });

    test(
        'returns forceUpdate when currentBuild < minBuildNumber even if skipped',
        () {
      final result = evaluateUpdate(
        currentBuild: 1,
        currentVersion: '1.0.1',
        release: makeRelease(buildNumber: 5, minBuildNumber: 2),
        manual: false,
        checkInterval: const Duration(hours: 6),
        skippedBuild: 5,
        now: now,
      );

      expect(result.status, UpdateStatus.forceUpdate);
      expect(result.isForceUpdate, isTrue);
      expect(result.hasUpdate, isTrue);
    });

    test('returns skipped on background check if skippedBuild matches', () {
      final result = evaluateUpdate(
        currentBuild: 3,
        currentVersion: '1.0.3',
        release: makeRelease(buildNumber: 5, minBuildNumber: 2),
        manual: false,
        checkInterval: const Duration(hours: 6),
        skippedBuild: 5,
        now: now,
      );

      expect(result.status, UpdateStatus.skipped);
      expect(result.hasUpdate, isFalse);
    });

    test(
        'returns softUpdate on manual check even if build was previously skipped',
        () {
      final result = evaluateUpdate(
        currentBuild: 3,
        currentVersion: '1.0.3',
        release: makeRelease(buildNumber: 5, minBuildNumber: 2),
        manual: true,
        checkInterval: const Duration(hours: 6),
        skippedBuild: 5,
        now: now,
      );

      expect(result.status, UpdateStatus.softUpdate);
    });

    test('returns softUpdate when newer build exceeds skippedBuild', () {
      final result = evaluateUpdate(
        currentBuild: 3,
        currentVersion: '1.0.3',
        release: makeRelease(buildNumber: 6, minBuildNumber: 2),
        manual: false,
        checkInterval: const Duration(hours: 6),
        skippedBuild: 5,
        now: now,
      );

      expect(result.status, UpdateStatus.softUpdate);
    });
  });
}
