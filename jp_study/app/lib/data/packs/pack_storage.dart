import 'dart:io';

import 'package:path/path.dart' as p;

const stagingSuffix = '__staging';
const oldSuffix = '__old';

/// Vị trí lưu gói trên đĩa. Thư mục gốc được inject để test dùng thư mục tạm.
///
/// - `packsRoot/<pack_id>/`           : gói đang dùng (manifest + data + media)
/// - `packsRoot/<pack_id>__staging/`  : đang giải nén/chờ đổi tên
/// - `packsRoot/<pack_id>__old/`      : bản cũ chờ xoá
/// - `cacheDir`                       : file `.jpack` tạm (tải từ Drive, bản sao do file picker tạo)
class PackStorage {
  PackStorage({required this.packsRoot, required this.cacheDir});

  final Directory packsRoot;
  final Directory cacheDir;

  Directory packDir(String packId) => Directory(p.join(packsRoot.path, packId));
  Directory stagingDir(String packId) => Directory(p.join(packsRoot.path, '$packId$stagingSuffix'));
  Directory oldDir(String packId) => Directory(p.join(packsRoot.path, '$packId$oldSuffix'));

  /// File media của gói theo đường dẫn tương đối trong gói (`media/audio/x.mp3`).
  File mediaFile(String packId, String ref) => File(p.join(packsRoot.path, packId, ref));

  void ensureDirs() {
    packsRoot.createSync(recursive: true);
    cacheDir.createSync(recursive: true);
  }

  bool isInCache(String path) => p.isWithin(cacheDir.absolute.path, File(path).absolute.path);
}

/// Xoá thư mục nếu tồn tại (bỏ qua nếu không xoá được, vd file đang bị khoá — sẽ dọn lần khởi động sau).
bool tryDeleteDir(Directory d) {
  try {
    if (d.existsSync()) d.deleteSync(recursive: true);
    return true;
  } on FileSystemException {
    return false;
  }
}

void tryDeleteFile(File f) {
  try {
    if (f.existsSync()) f.deleteSync();
  } on FileSystemException {
    // bỏ qua; dọn lúc khởi động
  }
}
