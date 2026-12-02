import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../packs/pack_source.dart';
import 'drive_auth.dart';

const _folderMime = 'application/vnd.google-apps.folder';

final _folderIdRe = RegExp(r'^[A-Za-z0-9_-]{10,}$');

/// Chấp nhận Folder ID thuần hoặc link Drive (`.../folders/<id>?...`, `...?id=<id>`); trả null nếu không hợp lệ.
String? parseDriveFolderId(String input) {
  final s = input.trim();
  if (s.isEmpty) return null;
  final m = RegExp(r'/folders/([A-Za-z0-9_-]+)').firstMatch(s) ?? RegExp(r'[?&]id=([A-Za-z0-9_-]+)').firstMatch(s);
  final id = m?.group(1) ?? s;
  return _folderIdRe.hasMatch(id) ? id : null;
}

/// Gọi Drive v3 REST bằng `package:http` (test bằng `MockClient`).
class DriveApi {
  DriveApi({required this.client, required this.tokenProvider, this.timeout = const Duration(seconds: 30)});

  final http.Client client;
  final Future<String> Function() tokenProvider;
  final Duration timeout;

  static const base = 'https://www.googleapis.com/drive/v3';
  static const _fields = 'nextPageToken,files(id,name,mimeType,size,md5Checksum,modifiedTime)';

  Future<Map<String, String>> _headers() async => {'Authorization': 'Bearer ${await tokenProvider()}'};

  /// Duyệt đệ quy [folderId] (BFS), bỏ file trong thùng rác, chỉ lấy đuôi `.jpack`.
  /// [maxFolders] chặn vòng lặp/cây quá lớn.
  Future<List<RemotePack>> listJpacks(String folderId, {int maxFolders = 200}) async {
    if (parseDriveFolderId(folderId) != folderId.trim()) {
      throw const PackSourceException('Folder ID không hợp lệ. Hãy dán Folder ID hoặc link thư mục Drive.');
    }
    final out = <RemotePack>[];
    final queue = <String>[folderId.trim()];
    final seen = <String>{folderId.trim()};
    var visited = 0;
    while (queue.isNotEmpty) {
      if (++visited > maxFolders) {
        throw PackSourceException('Thư mục Drive có quá nhiều thư mục con (> $maxFolders).');
      }
      final current = queue.removeAt(0);
      String? pageToken;
      do {
        final uri = Uri.parse('$base/files').replace(queryParameters: {
          'q': "'$current' in parents and trashed=false",
          'fields': _fields,
          'pageSize': '1000',
          'supportsAllDrives': 'true',
          'includeItemsFromAllDrives': 'true',
          'orderBy': 'name',
          'pageToken': ?pageToken,
        });
        final json = await _getJson(uri);
        for (final f in (json['files'] as List? ?? const [])) {
          if (f is! Map<String, Object?>) continue;
          final id = f['id'];
          final name = f['name'];
          if (id is! String || name is! String) continue;
          if (f['mimeType'] == _folderMime) {
            if (seen.add(id)) queue.add(id);
          } else if (name.toLowerCase().endsWith('.jpack')) {
            out.add(RemotePack(
              id: id,
              name: name,
              size: int.tryParse('${f['size'] ?? ''}'),
              md5: (f['md5Checksum'] as String?)?.toLowerCase(),
              modifiedTime: DateTime.tryParse('${f['modifiedTime'] ?? ''}'),
            ));
          }
        }
        pageToken = json['nextPageToken'] as String?;
      } while (pageToken != null);
    }
    out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return out;
  }

  Future<Map<String, Object?>> _getJson(Uri uri) async {
    try {
      final res = await client.get(uri, headers: await _headers()).timeout(timeout);
      if (res.statusCode != 200) throw _httpError(res.statusCode);
      return _decode(utf8.decode(res.bodyBytes));
    } on PackSourceException {
      rethrow;
    } on DriveAuthException {
      rethrow;
    } on TimeoutException {
      throw const PackSourceException('Kết nối tới Google Drive quá chậm (hết thời gian chờ).');
    } on SocketException {
      throw const PackSourceException('Không có kết nối mạng. Hãy bật mạng để lấy danh sách gói.');
    } on http.ClientException {
      throw const PackSourceException('Không có kết nối mạng. Hãy bật mạng để lấy danh sách gói.');
    }
  }

  Map<String, Object?> _decode(String body) {
    try {
      final j = jsonDecode(body);
      if (j is Map<String, Object?>) return j;
    } on FormatException {
      // rơi xuống lỗi chung
    }
    throw const PackSourceException('Google Drive trả về dữ liệu không đọc được.');
  }

  PackSourceException _httpError(int code) => switch (code) {
        401 => const PackSourceException('Phiên đăng nhập Google đã hết hạn. Hãy đăng nhập lại.'),
        403 => const PackSourceException(
            'Không có quyền truy cập thư mục Drive (403). Kiểm tra tài khoản có trong Test users, đã bật Drive API và thư mục đã chia sẻ cho tài khoản này.'),
        404 => const PackSourceException('Không tìm thấy thư mục/tệp trên Drive (404). Kiểm tra lại Folder ID và quyền chia sẻ.'),
        429 => const PackSourceException('Google Drive đang giới hạn tần suất truy cập (429). Hãy thử lại sau ít phút.'),
        >= 500 => PackSourceException('Google Drive đang gặp sự cố ($code). Hãy thử lại sau.'),
        _ => PackSourceException('Google Drive trả về lỗi $code.'),
      };

  /// Tải `alt=media` dạng stream vào [dest] (qua file `.part`, xong mới đổi tên). Huỷ được bằng [cancel].
  Future<File> download(RemotePack pack, File dest, {ProgressCallback? onProgress, CancelToken? cancel}) async {
    final part = File('${dest.path}.part');
    part.parent.createSync(recursive: true);
    IOSink? sink;
    try {
      final uri = Uri.parse('$base/files/${Uri.encodeComponent(pack.id)}').replace(queryParameters: {
        'alt': 'media',
        'supportsAllDrives': 'true',
      });
      final req = http.Request('GET', uri)..headers.addAll(await _headers());
      final res = await client.send(req).timeout(timeout);
      if (res.statusCode != 200) {
        await res.stream.drain<void>();
        throw _httpError(res.statusCode);
      }
      final total = res.contentLength ?? pack.size;
      sink = part.openWrite();
      var received = 0;
      onProgress?.call(0, total);
      await for (final chunk in res.stream.timeout(timeout)) {
        if (cancel?.isCancelled ?? false) throw const OperationCancelled();
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (cancel?.isCancelled ?? false) throw const OperationCancelled();
      if (total != null && received != total) {
        throw PackSourceException('Tải chưa đủ dữ liệu ($received/$total byte). Hãy thử lại.');
      }
      if (dest.existsSync()) dest.deleteSync();
      return part.renameSync(dest.path);
    } on TimeoutException {
      throw const PackSourceException('Kết nối tới Google Drive quá chậm khi tải gói. Hãy thử lại.');
    } on SocketException {
      throw const PackSourceException('Mất kết nối mạng khi đang tải gói. Hãy thử lại.');
    } on http.ClientException {
      throw const PackSourceException('Mất kết nối mạng khi đang tải gói. Hãy thử lại.');
    } finally {
      try {
        await sink?.close();
      } catch (_) {}
      if (part.existsSync()) part.deleteSync();
    }
  }
}

