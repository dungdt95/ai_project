import 'dart:convert';
import 'dart:io';

import 'package:app_updater/app_updater.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HttpServer server;
  late Directory tempDir;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    tempDir = await Directory.systemTemp.createTemp('app_updater_http_test_');
  });

  tearDown(() async {
    await server.close(force: true);
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  String baseUrl() => 'http://${server.address.address}:${server.port}';

  group('HttpManifestClient', () {
    test('fetches manifest following 302 redirect', () async {
      final apkBytes = utf8.encode('fake-apk-binary');
      final apkHash = sha256.convert(apkBytes).toString();

      String? seenCacheBuster;
      server.listen((request) async {
        if (request.uri.path == '/manifest') {
          seenCacheBuster = request.uri.queryParameters['t'];
          request.response.statusCode = HttpStatus.found;
          request.response.headers
              .set(HttpHeaders.locationHeader, '/real-manifest');
          await request.response.close();
          return;
        }
        if (request.uri.path == '/real-manifest') {
          request.response.statusCode = HttpStatus.ok;
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({
              'schema_version': 1,
              'apps': {
                'quanlychitieu': {
                  'app_name': 'Quản Lý Thu Chi',
                  'latest_version': '2.1.0',
                  'build_number': 10,
                  'min_build_number': 5,
                  'changelog': '- Sửa lỗi',
                  'android': {
                    'url': '${baseUrl()}/app.apk',
                    'sha256': apkHash,
                    'size_bytes': apkBytes.length,
                  },
                },
              },
            }),
          );
          await request.response.close();
          return;
        }
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
      });

      final client = HttpManifestClient(
        clock: () => DateTime.fromMillisecondsSinceEpoch(1700000000000),
      );
      final info = await client.fetchRelease(
        manifestUrl: '${baseUrl()}/manifest',
        appId: 'quanlychitieu',
        timeout: const Duration(seconds: 5),
      );

      expect(seenCacheBuster, '1700000000000');
      expect(info.latestVersion, '2.1.0');
      expect(info.buildNumber, 10);
      expect(info.sha256, apkHash);
    });

    test('throws ManifestFetchException on HTTP 500 or invalid JSON', () async {
      server.listen((request) async {
        if (request.uri.path == '/error') {
          request.response.statusCode = HttpStatus.internalServerError;
          await request.response.close();
          return;
        }
        request.response.statusCode = HttpStatus.ok;
        request.response.write('not-json');
        await request.response.close();
      });

      final client = HttpManifestClient();
      await expectLater(
        () => client.fetchRelease(
          manifestUrl: '${baseUrl()}/error',
          appId: 'quanlychitieu',
          timeout: const Duration(seconds: 5),
        ),
        throwsA(isA<ManifestFetchException>()),
      );

      await expectLater(
        () => client.fetchRelease(
          manifestUrl: '${baseUrl()}/bad',
          appId: 'quanlychitieu',
          timeout: const Duration(seconds: 5),
        ),
        throwsA(isA<ManifestFetchException>()),
      );
    });

    test('throws ManifestFetchException on timeout', () async {
      server.listen((request) async {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        request.response.statusCode = HttpStatus.ok;
        await request.response.close();
      });

      final client = HttpManifestClient();
      await expectLater(
        () => client.fetchRelease(
          manifestUrl: '${baseUrl()}/slow',
          appId: 'quanlychitieu',
          timeout: const Duration(milliseconds: 50),
        ),
        throwsA(isA<ManifestFetchException>()),
      );
    });
  });

  group('HttpApkDownloader & cleanupOldApks', () {
    test(
        'downloads APK via redirect, verifies SHA-256, and renames .part to .apk',
        () async {
      final payload = List<int>.generate(65536, (i) => i % 251);
      final expectedHash = sha256.convert(payload).toString().toUpperCase();

      server.listen((request) async {
        if (request.uri.path == '/download') {
          request.response.statusCode = HttpStatus.found;
          request.response.headers
              .set(HttpHeaders.locationHeader, '/cdn/app.apk');
          await request.response.close();
          return;
        }
        request.response.statusCode = HttpStatus.ok;
        request.response.contentLength = payload.length;
        request.response.add(payload.sublist(0, 16384));
        await request.response.flush();
        request.response.add(payload.sublist(16384));
        await request.response.close();
      });

      final release = ReleaseInfo(
        appId: 'quanlychitieu',
        appName: 'Quản Lý Thu Chi',
        latestVersion: '2.1.0',
        buildNumber: 10,
        minBuildNumber: 1,
        changelog: '',
        publishedAt: null,
        apkUrl: '${baseUrl()}/download',
        sha256: expectedHash,
        sizeBytes: payload.length,
      );

      final progressEvents = <DownloadProgress>[];
      final downloader = HttpApkDownloader();
      final file = await downloader.downloadAndVerify(
        release: release,
        cacheRootDir: tempDir,
        timeout: const Duration(seconds: 5),
        onProgress: progressEvents.add,
      );

      expect(await file.exists(), isTrue);
      expect(file.path.endsWith('quanlychitieu-10.apk'), isTrue);
      expect(await file.readAsBytes(), payload);
      expect(
        File('${file.path}.part').existsSync(),
        isFalse,
      );
      expect(progressEvents.isNotEmpty, isTrue);
      expect(progressEvents.last.receivedBytes, payload.length);
      expect(progressEvents.last.percent, 100);
    });

    test('deletes .part and throws ApkDownloadException on SHA-256 mismatch',
        () async {
      final payload = utf8.encode('corrupted-apk-bytes');
      const wrongHash =
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

      server.listen((request) async {
        request.response.statusCode = HttpStatus.ok;
        request.response.contentLength = payload.length;
        request.response.add(payload);
        await request.response.close();
      });

      final release = ReleaseInfo(
        appId: 'quanlychitieu',
        appName: 'Quản Lý Thu Chi',
        latestVersion: '2.1.0',
        buildNumber: 11,
        minBuildNumber: 1,
        changelog: '',
        publishedAt: null,
        apkUrl: '${baseUrl()}/bad.apk',
        sha256: wrongHash,
        sizeBytes: payload.length,
      );

      final downloader = HttpApkDownloader();
      await expectLater(
        () => downloader.downloadAndVerify(
          release: release,
          cacheRootDir: tempDir,
          timeout: const Duration(seconds: 5),
        ),
        throwsA(isA<ApkDownloadException>()),
      );

      final updatesDir = Directory(
        '${tempDir.path}${Platform.pathSeparator}app_updater',
      );
      final remaining = updatesDir.existsSync()
          ? updatesDir.listSync().map((e) => e.path).toList()
          : <String>[];
      expect(remaining, isEmpty);
    });

    test('cancels active download and cleans up .part file', () async {
      final cancelToken = DownloadCancelToken();

      server.listen((request) async {
        request.response.bufferOutput = false;
        request.response.statusCode = HttpStatus.ok;
        request.response.contentLength = 100000;
        request.response.add(List<int>.filled(1024, 1));
        await request.response.flush();
        await Future<void>.delayed(const Duration(seconds: 2));
        try {
          await request.response.close();
        } catch (_) {}
      });

      final release = ReleaseInfo(
        appId: 'quanlychitieu',
        appName: 'Quản Lý Thu Chi',
        latestVersion: '2.1.0',
        buildNumber: 12,
        minBuildNumber: 1,
        changelog: '',
        publishedAt: null,
        apkUrl: '${baseUrl()}/slow.apk',
        sha256:
            'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
        sizeBytes: 100000,
      );

      final downloader = HttpApkDownloader();
      await expectLater(
        () => downloader.downloadAndVerify(
          release: release,
          cacheRootDir: tempDir,
          timeout: const Duration(seconds: 5),
          cancelToken: cancelToken,
          onProgress: (progress) {
            if (progress.receivedBytes > 0) {
              cancelToken.cancel();
            }
          },
        ),
        throwsA(isA<DownloadCancelledException>()),
      );

      final partFile = File(
        '${tempDir.path}${Platform.pathSeparator}app_updater${Platform.pathSeparator}quanlychitieu-12.apk.part',
      );
      expect(await partFile.exists(), isFalse);
    });

    test('cleanupOldApks removes only .apk and .apk.part files', () async {
      final updatesDir = Directory(
        '${tempDir.path}${Platform.pathSeparator}app_updater',
      );
      await updatesDir.create(recursive: true);

      final oldApk = File('${updatesDir.path}${Platform.pathSeparator}old.apk');
      final partApk =
          File('${updatesDir.path}${Platform.pathSeparator}new.apk.part');
      final keepFile =
          File('${updatesDir.path}${Platform.pathSeparator}keep.txt');

      await oldApk.writeAsString('1');
      await partApk.writeAsString('2');
      await keepFile.writeAsString('3');

      await cleanupOldApks(updatesDir);

      expect(await oldApk.exists(), isFalse);
      expect(await partApk.exists(), isFalse);
      expect(await keepFile.exists(), isTrue);
    });
  });
}
