import 'package:app_updater/app_updater.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const validSha256 =
      'A1B2C3D4E5F60718293A4B5C6D7E8F90123456789ABCDEF0123456789ABCDEF0';

  Map<String, dynamic> validManifest({
    Map<String, dynamic>? appOverrides,
    Map<String, dynamic>? androidOverrides,
  }) {
    final android = <String, dynamic>{
      'url': 'https://github.com/example/releases/download/v1.0.2/app.apk',
      'sha256': validSha256,
      'size_bytes': 12345678,
      ...?androidOverrides,
    };
    final app = <String, dynamic>{
      'app_name': 'Quản Lý Thu Chi',
      'latest_version': '1.0.2',
      'build_number': 5,
      'min_build_number': 2,
      'changelog': '- Sửa lỗi đồng bộ\n- Cải thiện tốc độ',
      'published_at': '2026-12-11T10:00:00Z',
      'android': android,
      ...?appOverrides,
    };
    return <String, dynamic>{
      'schema_version': 1,
      'apps': <String, dynamic>{
        'quanlychitieu': app,
      },
    };
  }

  group('ReleaseInfo.fromManifestJson', () {
    test('parses valid manifest and normalizes sha256 to lowercase', () {
      final info = ReleaseInfo.fromManifestJson(
        validManifest(),
        'quanlychitieu',
      );

      expect(info.appId, 'quanlychitieu');
      expect(info.appName, 'Quản Lý Thu Chi');
      expect(info.latestVersion, '1.0.2');
      expect(info.buildNumber, 5);
      expect(info.minBuildNumber, 2);
      expect(info.changelog, '- Sửa lỗi đồng bộ\n- Cải thiện tốc độ');
      expect(info.publishedAt, DateTime.utc(2026, 12, 11, 10));
      expect(
        info.apkUrl,
        'https://github.com/example/releases/download/v1.0.2/app.apk',
      );
      expect(info.sha256, validSha256.toLowerCase());
      expect(info.sizeBytes, 12345678);
    });

    test('uses safe defaults when optional fields are omitted', () {
      final root = validManifest(
        appOverrides: <String, dynamic>{
          'app_name': null,
          'min_build_number': null,
          'changelog': null,
          'published_at': null,
        },
        androidOverrides: <String, dynamic>{
          'size_bytes': null,
        },
      );

      final info = ReleaseInfo.fromManifestJson(root, 'quanlychitieu');
      expect(info.appName, 'quanlychitieu');
      expect(info.minBuildNumber, 1);
      expect(info.changelog, '');
      expect(info.publishedAt, isNull);
      expect(info.sizeBytes, 0);
    });

    test('throws FormatException when apps map is missing or invalid', () {
      expect(
        () =>
            ReleaseInfo.fromManifestJson(<String, dynamic>{}, 'quanlychitieu'),
        throwsFormatException,
      );
      expect(
        () => ReleaseInfo.fromManifestJson(
          <String, dynamic>{'apps': <Object>[]},
          'quanlychitieu',
        ),
        throwsFormatException,
      );
    });

    test('throws FormatException when appId does not exist', () {
      expect(
        () => ReleaseInfo.fromManifestJson(validManifest(), 'unknown_app'),
        throwsFormatException,
      );
    });

    test('throws FormatException on invalid build_number or min_build_number',
        () {
      expect(
        () => ReleaseInfo.fromManifestJson(
          validManifest(appOverrides: {'build_number': 0}),
          'quanlychitieu',
        ),
        throwsFormatException,
      );
      expect(
        () => ReleaseInfo.fromManifestJson(
          validManifest(appOverrides: {'build_number': '5'}),
          'quanlychitieu',
        ),
        throwsFormatException,
      );
      expect(
        () => ReleaseInfo.fromManifestJson(
          validManifest(appOverrides: {'min_build_number': -1}),
          'quanlychitieu',
        ),
        throwsFormatException,
      );
    });

    test('throws FormatException on invalid apk url scheme or empty host', () {
      expect(
        () => ReleaseInfo.fromManifestJson(
          validManifest(androidOverrides: {'url': 'ftp://example.com/a.apk'}),
          'quanlychitieu',
        ),
        throwsFormatException,
      );
      expect(
        () => ReleaseInfo.fromManifestJson(
          validManifest(androidOverrides: {'url': 'https:///a.apk'}),
          'quanlychitieu',
        ),
        throwsFormatException,
      );
    });

    test('throws FormatException on invalid sha256', () {
      expect(
        () => ReleaseInfo.fromManifestJson(
          validManifest(androidOverrides: {'sha256': 'abc123'}),
          'quanlychitieu',
        ),
        throwsFormatException,
      );
      expect(
        () => ReleaseInfo.fromManifestJson(
          validManifest(
            androidOverrides: {
              'sha256':
                  'zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz',
            },
          ),
          'quanlychitieu',
        ),
        throwsFormatException,
      );
    });
  });
}
