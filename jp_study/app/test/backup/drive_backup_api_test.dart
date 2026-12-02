import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jpstudy/data/backup/backup_meta.dart';
import 'package:jpstudy/data/backup/drive_backup_api.dart';
import 'package:jpstudy/data/drive/drive_api.dart';
import 'package:path/path.dart' as p;

http.Response json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});

void main() {
  late Directory tmp;
  final requests = <http.Request>[];

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('jpstudy_drivebk_');
    requests.clear();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  DriveBackupApi apiFor(Future<http.Response> Function(http.Request) handler) => DriveBackupApi(
    DriveApi(
      client: MockClient((req) {
        requests.add(req);
        return handler(req);
      }),
      tokenProvider: () async => 'tok123',
    ),
  );

  test('ensureBackupFolder: dùng thư mục _Backups đã có, không tạo mới', () async {
    final api = apiFor((req) async {
      expect(req.headers['Authorization'], 'Bearer tok123');
      return json({
        'files': [
          {'id': 'bk1', 'name': '_Backups'},
        ],
      });
    });
    expect(await api.ensureBackupFolder('parent_folder_1'), 'bk1');
    expect(requests, hasLength(1));
    final q = requests.single.url.queryParameters['q']!;
    expect(q, contains("'parent_folder_1' in parents"));
    expect(q, contains("name='_Backups'"));
    expect(q, contains('trashed=false'));
  });

  test('ensureBackupFolder: chưa có thì tạo trong thư mục gói', () async {
    final api = apiFor((req) async {
      if (req.method == 'GET') return json({'files': []});
      expect(req.method, 'POST');
      final body = jsonDecode(req.body) as Map<String, Object?>;
      expect(body['name'], '_Backups');
      expect(body['mimeType'], 'application/vnd.google-apps.folder');
      expect(body['parents'], ['parent_folder_1']);
      return json({'id': 'new_bk'});
    });
    expect(await api.ensureBackupFolder('parent_folder_1'), 'new_bk');
  });

  test('ensureBackupFolder: không tạo được trong thư mục gói (403) thì dùng _Backups ở gốc My Drive', () async {
    final api = apiFor((req) async {
      final q = req.url.queryParameters['q'] ?? '';
      if (req.method == 'GET') return json({'files': []});
      final body = jsonDecode(req.body) as Map<String, Object?>;
      if (body.containsKey('parents')) return json({'error': 'forbidden'}, 403);
      expect(q, '');
      return json({'id': 'root_bk'});
    });
    expect(await api.ensureBackupFolder('parent_folder_1'), 'root_bk');
    expect(requests.where((r) => r.method == 'POST'), hasLength(2));
  });

  test('upload: multipart/related chứa metadata (name, parents) và nội dung file', () async {
    final file = File(p.join(tmp.path, 'jpstudy_backup_2026-11-27_0900.jpbackup'))
      ..writeAsBytesSync([80, 75, 3, 4, 9, 9]);
    final api = apiFor((req) async {
      expect(req.method, 'POST');
      expect(req.url.path, '/upload/drive/v3/files');
      expect(req.url.queryParameters['uploadType'], 'multipart');
      expect(req.headers['Authorization'], 'Bearer tok123');
      final ct = req.headers['Content-Type']!;
      expect(ct, startsWith('multipart/related; boundary='));
      final boundary = ct.split('boundary=').last;
      final bodyText = latin1.decode(req.bodyBytes);
      expect(bodyText, startsWith('--$boundary\r\n'));
      expect(bodyText, endsWith('\r\n--$boundary--'));
      final parts = bodyText.split('--$boundary');
      final meta = jsonDecode(parts[1].split('\r\n\r\n')[1].trim()) as Map<String, Object?>;
      expect(meta, {
        'name': 'jpstudy_backup_2026-11-27_0900.jpbackup',
        'parents': ['bk1'],
      });
      final end = req.bodyBytes.length - boundary.length - 6;
      expect(req.bodyBytes.sublist(end - 6, end), [80, 75, 3, 4, 9, 9]);
      return json({'id': 'f1', 'name': meta['name'], 'size': '6', 'modifiedTime': '2026-11-27T02:00:00.000Z'});
    });
    final r = await api.upload(file, 'bk1');
    expect((r.id, r.size), ('f1', 6));
  });

  test('upload: lỗi 403/401/mạng → BackupException tiếng Việt', () async {
    final file = File(p.join(tmp.path, 'a.jpbackup'))..writeAsBytesSync([1]);
    await expectLater(
      apiFor((_) async => json({}, 403)).upload(file, 'bk1'),
      throwsA(isA<BackupException>().having((e) => e.message, 'm', contains('từ chối ghi'))),
    );
    await expectLater(
      apiFor((_) async => json({}, 401)).upload(file, 'bk1'),
      throwsA(isA<BackupException>().having((e) => e.message, 'm', contains('hết hạn'))),
    );
    await expectLater(
      apiFor((_) async => throw const SocketException('x')).upload(file, 'bk1'),
      throwsA(isA<BackupException>().having((e) => e.message, 'm', contains('mạng'))),
    );
  });

  test('list: chỉ lấy .jpbackup, mới nhất trước, đi qua nhiều trang', () async {
    final api = apiFor((req) async {
      if (req.url.queryParameters['pageToken'] == null) {
        return json({
          'nextPageToken': 'p2',
          'files': [
            {'id': 'a', 'name': 'old.jpbackup', 'size': '10', 'modifiedTime': '2026-11-01T00:00:00Z'},
            {'id': 'x', 'name': 'ghi_chu.txt', 'modifiedTime': '2026-11-30T00:00:00Z'},
          ],
        });
      }
      return json({
        'files': [
          {'id': 'b', 'name': 'NEW.JPBACKUP', 'size': '20', 'modifiedTime': '2026-11-20T00:00:00Z'},
        ],
      });
    });
    final list = await api.list('bk1');
    expect(list.map((e) => e.id), ['b', 'a']);
    expect(list.first.size, 20);
    expect(requests.first.url.queryParameters['q'], contains("'bk1' in parents"));
  });

  test('download: tải về file đúng nội dung', () async {
    final bytes = List.generate(500, (i) => i % 256);
    final api = apiFor((req) async {
      expect(req.url.path, endsWith('/files/fid'));
      expect(req.url.queryParameters['alt'], 'media');
      return http.Response.bytes(bytes, 200);
    });
    final dest = File(p.join(tmp.path, 'dl.jpbackup'));
    await api.download(const RemoteBackup(id: 'fid', name: 'a.jpbackup', size: 500), dest);
    expect(dest.readAsBytesSync(), bytes);
  });

  test('download: lỗi 404 → BackupException', () async {
    final api = apiFor((_) async => http.Response('', 404));
    await expectLater(
      api.download(const RemoteBackup(id: 'fid', name: 'a.jpbackup'), File(p.join(tmp.path, 'd'))),
      throwsA(isA<BackupException>()),
    );
  });
}
