import 'package:app_updater/app_updater.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const shaDefault =
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  const shaArm64 =
      'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
  const shaArmv7 =
      'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc';
  final now = DateTime.utc(2026, 12, 11, 12);

  Map<String, dynamic> manifestWithAbis({Object? abis}) => <String, dynamic>{
        'schema_version': 1,
        'apps': <String, dynamic>{
          'quanlychitieu': <String, dynamic>{
            'latest_version': '2.0.3',
            'build_number': 5,
            'min_build_number': 1,
            'android': <String, dynamic>{
              'url': 'https://example.com/default.apk',
              'sha256': shaDefault,
              'size_bytes': 100,
              if (abis != null) 'abis': abis,
            },
          },
        },
      };

  final validAbis = <String, dynamic>{
    'arm64-v8a': <String, dynamic>{
      'url': 'https://example.com/arm64.apk',
      'sha256': shaArm64,
      'size_bytes': 26,
    },
    'armeabi-v7a': <String, dynamic>{
      'url': 'https://example.com/armv7.apk',
      'sha256': shaArmv7,
      'size_bytes': 24,
    },
  };

  group('normalizeBuildNumber', () {
    test('strips split-per-abi offsets when manifest build is small', () {
      expect(normalizeBuildNumber(2003, manifestBuild: 4), 3);
      expect(normalizeBuildNumber(1003, manifestBuild: 4), 3);
      expect(normalizeBuildNumber(4003, manifestBuild: 4), 3);
    });

    test('keeps plain build numbers unchanged', () {
      expect(normalizeBuildNumber(3, manifestBuild: 4), 3);
      expect(normalizeBuildNumber(2000, manifestBuild: 4), 2000);
      expect(normalizeBuildNumber(5003, manifestBuild: 4), 5003);
    });

    test('does not truncate large date-style build numbers', () {
      expect(
        normalizeBuildNumber(20261211, manifestBuild: 20261212),
        20261211,
      );
      expect(normalizeBuildNumber(2003, manifestBuild: 2004), 2003);
    });
  });

  group('evaluateUpdate with split-per-abi versionCode', () {
    ReleaseInfo release(int build) => ReleaseInfo(
          appId: 'quanlychitieu',
          appName: 'Quản Lý Thu Chi',
          latestVersion: '2.0.$build',
          buildNumber: build,
          minBuildNumber: 1,
          changelog: '',
          publishedAt: null,
          apkUrl: 'https://example.com/app.apk',
          sha256: shaDefault,
          sizeBytes: 1,
        );

    UpdateCheckResult eval(int current, int manifest) => evaluateUpdate(
          currentBuild: current,
          currentVersion: '2.0.1',
          release: release(manifest),
          manual: true,
          checkInterval: const Duration(hours: 6),
          now: now,
        );

    test('arm64-v8a 2003 vs manifest 4 -> softUpdate', () {
      expect(eval(2003, 4).status, UpdateStatus.softUpdate);
    });

    test('arm64-v8a 2004 vs manifest 4 -> upToDate', () {
      expect(eval(2004, 4).status, UpdateStatus.upToDate);
    });

    test('armeabi-v7a 1003 vs manifest 4 -> softUpdate', () {
      expect(eval(1003, 4).status, UpdateStatus.softUpdate);
    });

    test('date-style build numbers compare as-is', () {
      expect(eval(20261211, 20261212).status, UpdateStatus.softUpdate);
      expect(eval(20261212, 20261212).status, UpdateStatus.upToDate);
    });
  });

  group('ReleaseInfo ABI artifacts', () {
    test('parses android.abis and resolves preferred ABI', () {
      final info = ReleaseInfo.fromManifestJson(
        manifestWithAbis(abis: validAbis),
        'quanlychitieu',
      );
      expect(info.abiArtifacts.keys,
          containsAll(<String>['arm64-v8a', 'armeabi-v7a']));

      final arm64 = info.resolveForAbis(['arm64-v8a', 'armeabi-v7a']);
      expect(arm64.apkUrl, 'https://example.com/arm64.apk');
      expect(arm64.sha256, shaArm64);
      expect(arm64.sizeBytes, 26);

      final armv7 = info.resolveForAbis(['armeabi-v7a', 'armeabi']);
      expect(armv7.apkUrl, 'https://example.com/armv7.apk');
      expect(armv7.sha256, shaArmv7);
    });

    test('falls back to default artifact when no ABI matches', () {
      final info = ReleaseInfo.fromManifestJson(
        manifestWithAbis(abis: validAbis),
        'quanlychitieu',
      );
      final resolved = info.resolveForAbis(['x86_64']);
      expect(resolved.apkUrl, 'https://example.com/default.apk');
      expect(resolved.sha256, shaDefault);
      expect(info.resolveForAbis(const []).apkUrl,
          'https://example.com/default.apk');
    });

    test('manifest without abis stays backward compatible', () {
      final info = ReleaseInfo.fromManifestJson(
        manifestWithAbis(),
        'quanlychitieu',
      );
      expect(info.abiArtifacts, isEmpty);
      expect(info.resolveForAbis(['arm64-v8a']).apkUrl,
          'https://example.com/default.apk');
    });

    test('rejects invalid ABI entries', () {
      expect(
        () => ReleaseInfo.fromManifestJson(
          manifestWithAbis(abis: 'not-a-map'),
          'quanlychitieu',
        ),
        throwsFormatException,
      );
      expect(
        () => ReleaseInfo.fromManifestJson(
          manifestWithAbis(abis: <String, dynamic>{
            'arm64-v8a': <String, dynamic>{
              'url': 'file:///sdcard/a.apk',
              'sha256': shaArm64,
            },
          }),
          'quanlychitieu',
        ),
        throwsFormatException,
      );
      expect(
        () => ReleaseInfo.fromManifestJson(
          manifestWithAbis(abis: <String, dynamic>{
            'arm64-v8a': <String, dynamic>{
              'url': 'https://example.com/a.apk',
              'sha256': 'short',
            },
          }),
          'quanlychitieu',
        ),
        throwsFormatException,
      );
    });
  });
}
