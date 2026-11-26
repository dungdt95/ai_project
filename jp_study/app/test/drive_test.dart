import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jpstudy/data/content_db/content_database.dart';
import 'package:jpstudy/data/drive/drive_api.dart';
import 'package:jpstudy/data/drive/drive_pack_source.dart';
import 'package:jpstudy/data/packs/pack_importer.dart';
import 'package:jpstudy/data/packs/pack_source.dart';
import 'package:path/path.dart' as p;

import 'support/pack_fixtures.dart';

const folderMime = 'application/vnd.google-apps.folder';

Map<String, Object?> file(String id, String name, {int? size, String? md5, bool trashed = false, String mime = 'application/octet-stream'}) => {
      'id': id,
      'name': name,
      'mimeType': mime,
      'size': ?size?.toString(),
      'md5Checksum': ?md5,
      'modifiedTime': '2026-11-26T10:00:00.000Z',
      '_trashed': trashed,
    };

Map<String, Object?> folder(String id, String name) => file(id, name, mime: folderMime);

/// Drive giả: `children[folderId]` là danh sách con. Tôn trọng `trashed=false` trong `q` và phân trang 2 phần tử/trang.
class FakeDrive {
  FakeDrive(this.children, {this.pageSize = 100});

  final Map<String, List<Map<String, Object?>>> children;
  final int pageSize;
  final requests = <Uri>[];
  final headers = <Map<String, String>>[];

  http.StreamedResponse _json(Object body, [int status = 200]) {
    final bytes = utf8.encode(jsonEncode(body));
    return http.StreamedResponse(Stream.value(bytes), status,
        contentLength: bytes.length, headers: {'content-type': 'application/json; charset=UTF-8'});
  }

  Future<http.StreamedResponse> handle(http.BaseRequest req) async {
    requests.add(req.url);
    headers.add(req.headers);
    final q = req.url.queryParameters['q'] ?? '';
    final m = RegExp(r"^'([^']+)' in parents and trashed=false$").firstMatch(q);
    if (m == null) return _json({'error': 'bad query: $q'}, 400);
    final list = children[m.group(1)];
    if (list == null) return _json({'error': 'notFound'}, 404);
    final visible = [for (final f in list) if (f['_trashed'] != true) f];
    final start = int.tryParse(req.url.queryParameters['pageToken'] ?? '') ?? 0;
    final page = visible.skip(start).take(pageSize).toList();
    final next = start + pageSize < visible.length ? '${start + pageSize}' : null;
    return _json({
      'files': [for (final f in page) {...f}..remove('_trashed')],
      'nextPageToken': ?next,
    });
  }
}

DriveApi apiWith(FakeDrive drive) => DriveApi(client: MockClient.streaming((r, _) => drive.handle(r)), tokenProvider: () async => 'tok123');

void main() {
  group('parseDriveFolderId', () {
    test('ID thuần, link thư mục, link ?id=', () {
      const id = '1AbCdEfGhIjKlMnOpQrStUvWxYz_-012';
      expect(parseDriveFolderId(id), id);
      expect(parseDriveFolderId('  $id '), id);
      expect(parseDriveFolderId('https://drive.google.com/drive/folders/$id?usp=sharing'), id);
      expect(parseDriveFolderId('https://drive.google.com/drive/u/0/folders/$id'), id);
      expect(parseDriveFolderId('https://drive.google.com/open?id=$id'), id);
    });
    test('không hợp lệ', () {
      expect(parseDriveFolderId(''), isNull);
      expect(parseDriveFolderId('abc'), isNull);
      expect(parseDriveFolderId("x' or '1'='1"), isNull, reason: 'chống chèn vào truy vấn q');
    });
  });

  group('listJpacks', () {
    test('duyệt đệ quy thư mục con, lọc .jpack (không phân biệt hoa thường), bỏ thùng rác, phân trang, chống vòng lặp', () async {
      final drive = FakeDrive({
        'ROOTROOTROOT': [
          file('f1', 'b_pack_v1.0.0.jpack', size: 1234, md5: 'ABCDEF0123456789ABCDEF0123456789'),
          file('f2', 'ghi_chu.txt', size: 5),
          file('f3', 'da_xoa_v1.0.0.jpack', size: 9, trashed: true),
          folder('SUBAAAAAAAA', 'con A'),
          folder('SUBBBBBBBBB', 'con B (rỗng)'),
        ],
        'SUBAAAAAAAA': [
          file('g1', 'A_Upper_v2.0.0.JPACK', size: 77, md5: '1' * 32),
          file('g2', 'anh.png'),
          file('g3', 'x_v1.0.0.jpack', size: 1),
          file('g4', 'y_v1.0.0.jpack', size: 2),
          folder('DEEPDEEPDEEP', 'con của A'),
          folder('ROOTROOTROOT', 'liên kết ngược về gốc'), // vòng lặp
        ],
        'SUBBBBBBBBB': [],
        'DEEPDEEPDEEP': [file('h1', 'sau_v3.1.4.jpack', size: 3)],
      }, pageSize: 2);
      final list = await apiWith(drive).listJpacks('ROOTROOTROOT');

      expect(list.map((e) => e.name), ['A_Upper_v2.0.0.JPACK', 'b_pack_v1.0.0.jpack', 'sau_v3.1.4.jpack', 'x_v1.0.0.jpack', 'y_v1.0.0.jpack']);
      final b = list.firstWhere((e) => e.id == 'f1');
      expect(b.size, 1234);
      expect(b.md5, 'abcdef0123456789abcdef0123456789', reason: 'md5 chuẩn hoá chữ thường');
      expect(b.modifiedTime, DateTime.utc(2026, 11, 26, 10));
      expect(list.any((e) => e.id == 'f3'), isFalse, reason: 'file trong thùng rác bị bỏ');

      // Mọi truy vấn đều có trashed=false, fields yêu cầu md5Checksum/modifiedTime, có Bearer token.
      for (final u in drive.requests) {
        expect(u.queryParameters['q'], contains('trashed=false'));
        expect(u.queryParameters['fields'], allOf(contains('md5Checksum'), contains('modifiedTime'), contains('size')));
      }
      expect(drive.headers.every((h) => h['Authorization'] == 'Bearer tok123'), isTrue);
      // Đã đi vào cả 4 thư mục (gốc + A + B + deep) và phân trang ở A.
      final visited = drive.requests.map((u) => u.queryParameters['q']!.split("'")[1]).toSet();
      expect(visited, {'ROOTROOTROOT', 'SUBAAAAAAAA', 'SUBBBBBBBBB', 'DEEPDEEPDEEP'});
      expect(drive.requests.where((u) => u.queryParameters['q']!.contains('SUBAAAAAAAA')).length, 3, reason: '6 mục / 2 mỗi trang');
    });

    test('folder id không hợp lệ → lỗi tiếng Việt, không gọi mạng', () async {
      final drive = FakeDrive({});
      await expectLater(apiWith(drive).listJpacks("x' or 'a"), throwsA(isA<PackSourceException>().having((e) => e.message, 'm', contains('Folder ID'))));
      expect(drive.requests, isEmpty);
    });

    Future<void> expectStatus(int code, String contains) async {
      final api = DriveApi(
        client: MockClient((r) async => http.Response('{}', code)),
        tokenProvider: () async => 't',
      );
      await expectLater(api.listJpacks('ROOTROOTROOT'), throwsA(isA<PackSourceException>().having((e) => e.message, 'm', stringContainsInOrder([contains]))));
    }

    test('ánh xạ lỗi HTTP sang tiếng Việt', () async {
      await expectStatus(401, 'đăng nhập lại');
      await expectStatus(403, 'quyền');
      await expectStatus(404, 'Folder ID');
      await expectStatus(429, 'giới hạn');
      await expectStatus(503, 'sự cố');
    });

    test('mất mạng → thông báo không có kết nối', () async {
      final api = DriveApi(client: MockClient((r) async => throw const SocketException('x')), tokenProvider: () async => 't');
      await expectLater(api.listJpacks('ROOTROOTROOT'), throwsA(isA<PackSourceException>().having((e) => e.message, 'm', contains('kết nối mạng'))));
      final api2 = DriveApi(client: MockClient((r) async => throw http.ClientException('x')), tokenProvider: () async => 't');
      await expectLater(api2.listJpacks('ROOTROOTROOT'), throwsA(isA<PackSourceException>()));
    });

    test('JSON không đọc được → lỗi rõ ràng', () async {
      final api = DriveApi(client: MockClient((r) async => http.Response('<html>', 200)), tokenProvider: () async => 't');
      await expectLater(api.listJpacks('ROOTROOTROOT'), throwsA(isA<PackSourceException>()));
    });
  });

  group('DrivePackSource', () {
    test('thiếu Folder ID → lỗi tiếng Việt', () {
      final src = DrivePackSource(api: apiWith(FakeDrive({})), folderId: () => '  ', cacheDir: Directory.systemTemp);
      expect(src.list, throwsA(isA<PackSourceException>()));
    });
  });

  group('tải về + MD5 + cài', () {
    late TestEnv env;
    late List<int> jpackBytes;
    setUp(() async {
      env = TestEnv.create();
      jpackBytes = (await env.buildSample()).readAsBytesSync();
    });
    tearDown(() => env.dispose());

    DrivePackSource sourceServing(List<int> bytes, {int chunk = 4096, Future<void> Function(int sent)? onChunk, int? declaredLength}) {
      final client = MockClient.streaming((req, _) async {
        expect(req.url.queryParameters['alt'], 'media');
        expect(req.url.path, endsWith('/files/FILE1'));
        Stream<List<int>> body() async* {
          for (var i = 0; i < bytes.length; i += chunk) {
            yield bytes.sublist(i, i + chunk > bytes.length ? bytes.length : i + chunk);
            await onChunk?.call(i + chunk);
          }
        }

        return http.StreamedResponse(body(), 200, contentLength: declaredLength ?? bytes.length);
      });
      return DrivePackSource(
        api: DriveApi(client: client, tokenProvider: () async => 't'),
        folderId: () => 'ROOTROOTROOT',
        cacheDir: env.storage.cacheDir,
      );
    }

    RemotePack remote({String? md5}) => RemotePack(id: 'FILE1', name: 'n5_sample_v1.0.0.jpack', size: jpackBytes.length, md5: md5);

    test('có % tiến trình tăng dần tới 100%, file tạm đặt trong cache, không còn .part', () async {
      final src = sourceServing(jpackBytes);
      final progress = <(int, int?)>[];
      final f = await src.download(remote(), onProgress: (r, t) => progress.add((r, t)));
      expect(p.dirname(f.path), env.storage.cacheDir.path);
      expect(f.lengthSync(), jpackBytes.length);
      expect(progress.length, greaterThan(2));
      expect(progress.first.$1, 0);
      expect(progress.last, (jpackBytes.length, jpackBytes.length));
      for (var i = 1; i < progress.length; i++) {
        expect(progress[i].$1, greaterThanOrEqualTo(progress[i - 1].$1));
      }
      expect(env.cacheEntries().where((n) => n.endsWith('.part')), isEmpty);
    });

    test('md5 đúng → cài được (source=drive, lưu drive_file_id & md5) và dọn file tạm', () async {
      final src = sourceServing(jpackBytes);
      final md5 = await _md5Hex(jpackBytes);
      final f = await src.download(remote(md5: md5));
      final res = await env.importer.install(f, source: 'drive', driveFileId: 'FILE1', expectedMd5: md5, deleteSourceFile: true);
      expect(res.packId, 'n5_sample');
      final row = (await env.content.getPack('n5_sample'))!;
      expect([row.source, row.driveFileId, row.md5], ['drive', 'FILE1', md5]);
      expect(f.existsSync(), isFalse);
      expect(env.cacheEntries(), isEmpty);
    });

    test('md5 lệch (tải hỏng) → từ chối, không cài, không còn file tạm', () async {
      final corrupted = [...jpackBytes]..[jpackBytes.length ~/ 2] ^= 0xFF;
      final src = sourceServing(corrupted);
      final f = await src.download(remote(md5: await _md5Hex(jpackBytes)));
      await expectLater(
        env.importer.install(f, source: 'drive', driveFileId: 'FILE1', expectedMd5: await _md5Hex(jpackBytes), deleteSourceFile: true),
        throwsA(isA<PackImportException>().having((e) => e.message, 'm', contains('MD5'))),
      );
      expect(await env.content.allPacks(), isEmpty);
      expect(env.cacheEntries(), isEmpty);
      expect(env.packsRootEntries(), isEmpty);
    });

    test('huỷ giữa chừng → OperationCancelled, không còn .part/file đích', () async {
      final token = CancelToken();
      final src = sourceServing(jpackBytes, chunk: 1024, onChunk: (sent) async {
        if (sent >= 3072) token.cancel();
      });
      await expectLater(src.download(remote(), cancel: token), throwsA(isA<OperationCancelled>()));
      expect(env.cacheEntries(), isEmpty);
    });

    test('server trả thiếu dữ liệu → báo lỗi tải chưa đủ, không để lại file', () async {
      final src = sourceServing(jpackBytes.sublist(0, 5000), declaredLength: jpackBytes.length);
      await expectLater(src.download(remote()), throwsA(isA<PackSourceException>().having((e) => e.message, 'm', contains('chưa đủ'))));
      expect(env.cacheEntries(), isEmpty);
    });

    test('HTTP 404 khi tải → lỗi tiếng Việt, không để lại file', () async {
      final src = DrivePackSource(
        api: DriveApi(client: MockClient.streaming((r, _) async => http.StreamedResponse(Stream.value(utf8.encode('{}')), 404)), tokenProvider: () async => 't'),
        folderId: () => 'ROOTROOTROOT',
        cacheDir: env.storage.cacheDir,
      );
      await expectLater(src.download(remote()), throwsA(isA<PackSourceException>().having((e) => e.message, 'm', contains('404'))));
      expect(env.cacheEntries(), isEmpty);
    });
  });

  group('driveStatusFor: Chưa tải / Đã cài / Có bản mới', () {
    PackRow row({String id = 'n5_sample', String version = '1.0.0', String? md5, String? driveId}) => PackRow(
          packId: id, name: id, version: version, packType: 'course_pack', jlptLevel: 'N5', source: 'drive',
          driveFileId: driveId, md5: md5, isEnabled: true, sizeBytes: 1, mediaDir: id, installedAt: 1,
        );
    RemotePack remote(String name, {String id = 'F1', String? md5}) => RemotePack(id: id, name: name, md5: md5);

    test('chưa cài', () {
      expect(driveStatusFor(remote('n5_sample_v1.0.0.jpack'), []), DriveItemStatus.notDownloaded);
      expect(driveStatusFor(remote('n5_sample_v1.0.0.jpack'), [row(id: 'khac')]), DriveItemStatus.notDownloaded);
      expect(driveStatusFor(remote('tenlung.jpack'), [row()]), DriveItemStatus.notDownloaded);
    });
    test('trùng md5 → đã cài', () {
      expect(driveStatusFor(remote('n5_sample_v1.0.0.jpack', md5: 'a' * 32), [row(md5: 'a' * 32, driveId: 'F1')]), DriveItemStatus.installed);
    });
    test('khác md5 cùng version (nội dung đổi) → có bản mới', () {
      expect(driveStatusFor(remote('n5_sample_v1.0.0.jpack', md5: 'b' * 32), [row(md5: 'a' * 32, driveId: 'F1')]), DriveItemStatus.updateAvailable);
    });
    test('version cao hơn → có bản mới (kể cả khi chưa có md5, khớp theo pack_id từ tên file)', () {
      expect(driveStatusFor(remote('n5_sample_v1.0.1.jpack', id: 'F2'), [row()]), DriveItemStatus.updateAvailable);
      expect(driveStatusFor(remote('n5_sample_v1.0.10.jpack', id: 'F2', md5: 'b' * 32), [row(version: '1.0.9', md5: 'a' * 32)]), DriveItemStatus.updateAvailable);
    });
    test('file Drive là bản cũ hơn bản đã cài → vẫn "Đã cài"', () {
      expect(driveStatusFor(remote('n5_sample_v1.0.0.jpack', md5: 'b' * 32), [row(version: '1.0.1', md5: 'a' * 32)]), DriveItemStatus.installed);
    });
    test('compareVersions', () {
      expect(compareVersions('1.0.10', '1.0.9'), greaterThan(0));
      expect(compareVersions('2.0.0', '10.0.0'), lessThan(0));
      expect(compareVersions('1.0.0-beta', '1.0.0'), 0);
    });
  });
}

Future<String> _md5Hex(List<int> bytes) async => md5.convert(bytes).toString();
