import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../drive/drive_api.dart';
import '../drive/drive_auth.dart';
import '../packs/pack_source.dart';
import 'backup_meta.dart';

const backupFolderName = '_Backups';
const _folderMime = 'application/vnd.google-apps.folder';
const _uploadBase = 'https://www.googleapis.com/upload/drive/v3/files';

/// Một bản sao lưu trên Drive.
class RemoteBackup {
  const RemoteBackup({required this.id, required this.name, this.size, this.modifiedTime});

  final String id;
  final String name;
  final int? size;
  final DateTime? modifiedTime;
}

/// Sao lưu lên/xuống thư mục `_Backups/` trên Drive (REST v3), dùng chung client + token với [DriveApi].
/// Đây là luồng duy nhất ngoài `DrivePackSource` được phép dùng mạng (DEV_RULES §2.6).
class DriveBackupApi {
  DriveBackupApi(this._api, {this.timeout = const Duration(seconds: 60)});

  final DriveApi _api;
  final Duration timeout;

  http.Client get _client => _api.client;

  Future<Map<String, String>> _headers() async => {'Authorization': 'Bearer ${await _api.tokenProvider()}'};

  /// Tìm thư mục `_Backups` (trong [parentId], hoặc ở gốc My Drive nếu đã phải dùng chỗ đó); null nếu chưa có.
  Future<String?> findBackupFolder(String parentId) async => await _findFolder(parentId) ?? await _findFolder('root');

  /// Tìm (hoặc tạo) thư mục `_Backups` trong [parentId] (thư mục gói). Nếu Drive không cho tạo trong thư mục đó
  /// (scope `drive.file` chỉ ghi được vào thứ app tạo ra → 403/404) thì dùng `_Backups` ở thư mục gốc My Drive.
  Future<String> ensureBackupFolder(String parentId) async {
    final existing = await _findFolder(parentId);
    if (existing != null) return existing;
    try {
      return await _createFolder(parentId);
    } on BackupException {
      final root = await _findFolder('root');
      return root ?? await _createFolder(null);
    }
  }

  Future<String?> _findFolder(String parentId) async {
    final uri = Uri.parse('${DriveApi.base}/files').replace(
      queryParameters: {
        'q': "'$parentId' in parents and name='$backupFolderName' and mimeType='$_folderMime' and trashed=false",
        'fields': 'files(id,name)',
        'pageSize': '10',
        'supportsAllDrives': 'true',
        'includeItemsFromAllDrives': 'true',
      },
    );
    final json = await _send(() async => _client.get(uri, headers: await _headers()));
    final files = json['files'];
    if (files is List && files.isNotEmpty && files.first is Map<String, Object?>) {
      final id = (files.first as Map<String, Object?>)['id'];
      if (id is String) return id;
    }
    return null;
  }

  Future<String> _createFolder(String? parentId) async {
    final uri = Uri.parse('${DriveApi.base}/files')
        .replace(queryParameters: {'supportsAllDrives': 'true', 'fields': 'id'});
    final body = jsonEncode({
      'name': backupFolderName,
      'mimeType': _folderMime,
      'parents': ?(parentId == null ? null : [parentId]),
    });
    final json = await _send(() async {
      final headers = {...await _headers(), 'Content-Type': 'application/json; charset=UTF-8'};
      return _client.post(uri, headers: headers, body: body);
    });
    final id = json['id'];
    if (id is! String) throw const BackupException('Google Drive không trả về ID thư mục _Backups.');
    return id;
  }

  /// Liệt kê các file `.jpbackup` trong [folderId], mới nhất trước.
  Future<List<RemoteBackup>> list(String folderId) async {
    final out = <RemoteBackup>[];
    String? pageToken;
    do {
      final uri = Uri.parse('${DriveApi.base}/files').replace(
        queryParameters: {
          'q': "'$folderId' in parents and trashed=false",
          'fields': 'nextPageToken,files(id,name,size,modifiedTime)',
          'pageSize': '200',
          'orderBy': 'modifiedTime desc',
          'supportsAllDrives': 'true',
          'includeItemsFromAllDrives': 'true',
          'pageToken': ?pageToken,
        },
      );
      final json = await _send(() async => _client.get(uri, headers: await _headers()));
      for (final f in (json['files'] as List? ?? const [])) {
        if (f is! Map<String, Object?>) continue;
        final id = f['id'];
        final name = f['name'];
        if (id is! String || name is! String || !name.toLowerCase().endsWith('.jpbackup')) continue;
        out.add(
          RemoteBackup(
            id: id,
            name: name,
            size: int.tryParse('${f['size'] ?? ''}'),
            modifiedTime: DateTime.tryParse('${f['modifiedTime'] ?? ''}'),
          ),
        );
      }
      pageToken = json['nextPageToken'] as String?;
    } while (pageToken != null);
    out.sort((a, b) => (b.modifiedTime ?? DateTime(0)).compareTo(a.modifiedTime ?? DateTime(0)));
    return out;
  }

  /// Upload [file] vào [folderId] bằng multipart/related (metadata JSON + nội dung). File sao lưu nhỏ nên đọc cả vào RAM.
  Future<RemoteBackup> upload(File file, String folderId, {String? name}) async {
    final fileName = name ?? file.uri.pathSegments.last;
    const boundary = 'jpstudy_backup_boundary_7f3a';
    final metadata = jsonEncode({
      'name': fileName,
      'parents': [folderId],
    });
    final builder = BytesBuilder(copy: false)
      ..add(utf8.encode('--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$metadata\r\n'))
      ..add(utf8.encode('--$boundary\r\nContent-Type: application/zip\r\n\r\n'))
      ..add(await file.readAsBytes())
      ..add(utf8.encode('\r\n--$boundary--'));
    final uri = Uri.parse(_uploadBase).replace(
      queryParameters: {'uploadType': 'multipart', 'supportsAllDrives': 'true', 'fields': 'id,name,size,modifiedTime'},
    );
    final bytes = builder.takeBytes();
    final json = await _send(() async {
      final headers = {...await _headers(), 'Content-Type': 'multipart/related; boundary=$boundary'};
      return _client.post(uri, headers: headers, body: bytes);
    }, uploading: true);
    final id = json['id'];
    if (id is! String) throw const BackupException('Google Drive không trả về ID của bản sao lưu vừa upload.');
    return RemoteBackup(
      id: id,
      name: (json['name'] as String?) ?? fileName,
      size: int.tryParse('${json['size'] ?? ''}'),
      modifiedTime: DateTime.tryParse('${json['modifiedTime'] ?? ''}'),
    );
  }

  /// Tải bản sao lưu về [dest] (tái dùng bộ tải stream + kiểm đủ byte của [DriveApi]).
  Future<File> download(RemoteBackup backup, File dest, {ProgressCallback? onProgress}) async {
    try {
      return await _api.download(
        RemotePack(id: backup.id, name: backup.name, size: backup.size),
        dest,
        onProgress: onProgress,
      );
    } on PackSourceException catch (e) {
      throw BackupException(e.message);
    }
  }

  Future<Map<String, Object?>> _send(Future<http.Response> Function() call, {bool uploading = false}) async {
    try {
      final res = await call().timeout(timeout);
      if (res.statusCode != 200) throw _httpError(res.statusCode, uploading);
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      if (j is Map<String, Object?>) return j;
      throw const BackupException('Google Drive trả về dữ liệu không đọc được.');
    } on BackupException {
      rethrow;
    } on DriveAuthException {
      rethrow;
    } on FormatException {
      throw const BackupException('Google Drive trả về dữ liệu không đọc được.');
    } on TimeoutException {
      throw const BackupException('Kết nối tới Google Drive quá chậm (hết thời gian chờ).');
    } on SocketException {
      throw const BackupException('Không có kết nối mạng. Hãy bật mạng để dùng sao lưu Drive.');
    } on http.ClientException {
      throw const BackupException('Không có kết nối mạng. Hãy bật mạng để dùng sao lưu Drive.');
    }
  }

  BackupException _httpError(int code, bool uploading) => switch (code) {
    401 => const BackupException('Phiên đăng nhập Google đã hết hạn. Hãy đăng nhập lại.'),
    403 => BackupException(
      uploading
          ? 'Google Drive từ chối ghi file (403). Kiểm tra quyền chỉnh sửa thư mục và dung lượng Drive còn trống.'
          : 'Không có quyền truy cập thư mục Drive (403). Kiểm tra tài khoản có trong Test users và đã bật Drive API.',
    ),
    404 => const BackupException(
      'Không tìm thấy thư mục/tệp trên Drive (404). Kiểm tra lại Folder ID trong Quản lý gói.',
    ),
    429 => const BackupException('Google Drive đang giới hạn tần suất truy cập (429). Hãy thử lại sau ít phút.'),
    >= 500 => BackupException('Google Drive đang gặp sự cố ($code). Hãy thử lại sau.'),
    _ => BackupException('Google Drive trả về lỗi $code.'),
  };
}
