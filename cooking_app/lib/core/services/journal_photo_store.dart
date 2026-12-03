import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

/// Nơi lưu ảnh nhật ký trong thư mục app (không dùng đường dẫn ảnh tạm của picker).
/// Test dùng thư mục tạm; bản thật nhận `getApplicationDocumentsDirectory()`.
abstract class JournalPhotoStore {
  /// Nén (≤ 1280px, JPEG 80) rồi ghi `journal/<logId>.jpg`; trả đường dẫn tương đối.
  Future<String> save(int logId, Uint8List bytes);

  /// Xoá file ảnh (bỏ qua nếu không còn hoặc đường dẫn lạ).
  Future<void> delete(String? relativePath);

  /// File ảnh để hiển thị; null nếu không có / đường dẫn không hợp lệ.
  File? resolve(String? relativePath);

  /// Đọc byte ảnh đã lưu (để gửi AI nhận xét); null nếu không đọc được.
  Future<Uint8List?> read(String? relativePath);
}

class FileJournalPhotoStore implements JournalPhotoStore {
  FileJournalPhotoStore(this._root, {required this._compress});

  static const String folder = 'journal';
  static final RegExp _validPath = RegExp(r'^journal/\d+\.jpg$');

  final Directory _root;
  final Future<Uint8List> Function(Uint8List raw) _compress;

  @override
  Future<String> save(int logId, Uint8List bytes) async {
    final dir = Directory(p.join(_root.path, folder));
    await dir.create(recursive: true);
    final relative = '$folder/$logId.jpg';
    final data = await _compress(bytes);
    await File(p.join(_root.path, folder, '$logId.jpg'))
        .writeAsBytes(data, flush: true);
    return relative;
  }

  @override
  File? resolve(String? relativePath) {
    if (relativePath == null || !_validPath.hasMatch(relativePath)) return null;
    return File(p.join(_root.path, relativePath));
  }

  @override
  Future<void> delete(String? relativePath) async {
    final file = resolve(relativePath);
    if (file == null) return;
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Không xoá được file mồ côi cũng không được làm hỏng thao tác xoá nhật ký.
    }
  }

  @override
  Future<Uint8List?> read(String? relativePath) async {
    final file = resolve(relativePath);
    if (file == null) return null;
    try {
      return await file.readAsBytes();
    } on FileSystemException {
      return null;
    }
  }
}
