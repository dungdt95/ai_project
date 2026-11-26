import 'dart:io';

import 'package:path/path.dart' as p;

import '../content_db/content_database.dart';
import '../packs/pack_source.dart';
import 'drive_api.dart';

/// Nguồn gói từ một thư mục Google Drive (duyệt đệ quy). Cần mạng — nguồn duy nhất (cùng backup) được dùng mạng.
class DrivePackSource implements PackSource {
  DrivePackSource({required this.api, required this.folderId, required this.cacheDir});

  final DriveApi api;

  /// Đọc Folder ID hiện tại tại thời điểm gọi (người dùng có thể đổi trong cài đặt).
  final String Function() folderId;
  final Directory cacheDir;

  @override
  Future<List<RemotePack>> list() {
    final id = folderId().trim();
    if (id.isEmpty) {
      throw const PackSourceException('Chưa nhập Folder ID của thư mục Google Drive chứa gói.');
    }
    return api.listJpacks(id);
  }

  @override
  Future<File> download(RemotePack pack, {ProgressCallback? onProgress, CancelToken? cancel}) {
    cacheDir.createSync(recursive: true);
    // Tên file theo id Drive (an toàn, không phụ thuộc tên do người dùng đặt).
    final dest = File(p.join(cacheDir.path, '${pack.id}.jpack'));
    return api.download(pack, dest, onProgress: onProgress, cancel: cancel);
  }
}

/// Trạng thái hiển thị của một gói trên Drive so với gói đã cài.
enum DriveItemStatus { notDownloaded, installed, updateAvailable }

/// So khớp gói Drive với gói đã cài: ưu tiên `drive_file_id`, sau đó `pack_id` theo tên file
/// `<pack_id>_v<version>.jpack`. Trùng md5 → Đã cài; khác md5 hoặc khác version → Có bản mới.
DriveItemStatus driveStatusFor(RemotePack remote, List<PackRow> installed) {
  PackRow? match;
  for (final r in installed) {
    if (r.driveFileId == remote.id) match = r;
  }
  final parsed = remote.parsedName;
  if (match == null && parsed != null) {
    for (final r in installed) {
      if (r.packId == parsed.packId) match = r;
    }
  }
  if (match == null) return DriveItemStatus.notDownloaded;
  if (remote.md5 != null && match.md5 != null && remote.md5 == match.md5) return DriveItemStatus.installed;
  if (parsed != null) {
    final c = compareVersions(parsed.version, match.version);
    if (c > 0) return DriveItemStatus.updateAvailable; // phiên bản mới hơn
    if (c < 0) return DriveItemStatus.installed; // file Drive là bản cũ hơn bản đã cài
  }
  // Cùng version (hoặc tên không có version): khác md5 nghĩa là nội dung đã đổi.
  final differs = remote.md5 != null && match.md5 != null && remote.md5 != match.md5;
  return differs ? DriveItemStatus.updateAvailable : DriveItemStatus.installed;
}

/// So sánh semver theo phần số `MAJOR.MINOR.PATCH` (bỏ qua hậu tố `-pre`/`+build`). <0, 0, >0.
int compareVersions(String a, String b) {
  List<int> parts(String v) {
    final core = v.split(RegExp(r'[-+]')).first.split('.');
    return [for (var i = 0; i < 3; i++) i < core.length ? int.tryParse(core[i]) ?? 0 : 0];
  }

  final x = parts(a), y = parts(b);
  for (var i = 0; i < 3; i++) {
    if (x[i] != y[i]) return x[i].compareTo(y[i]);
  }
  return 0;
}
