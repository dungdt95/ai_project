import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

/// Từ chối thao tác file nằm ngoài thư mục ảnh của app.
class PhotoStoreException implements Exception {
  const PhotoStoreException(this.message);

  final String message;

  @override
  String toString() => 'PhotoStoreException: $message';
}

/// Lưu ảnh đã xử lý ở `<appSupport>/items/<itemId>/<photoId>.jpg`.
/// Mọi thao tác xoá chỉ được diễn ra bên trong thư mục `items/` (DEV_RULES §3.4).
class PhotoStore {
  /// [supportDir] trả về thư mục dữ liệu app (`getApplicationSupportDirectory`).
  PhotoStore(this.supportDir);

  final Future<Directory> Function() supportDir;

  Future<String> _root() async =>
      p.normalize(p.join((await supportDir()).path, 'items'));

  /// Ghép [parts] dưới thư mục gốc; ném lỗi nếu kết quả nằm ngoài gốc.
  String _resolve(String root, List<String> parts) {
    final target = p.normalize(p.joinAll([root, ...parts]));
    if (!p.isWithin(root, target)) {
      throw const PhotoStoreException(
        'Đường dẫn nằm ngoài thư mục ảnh của ứng dụng.',
      );
    }
    return target;
  }

  /// Ghi [bytes] (JPEG đã xử lý) và trả về tên file `<photoId>.jpg`.
  Future<String> save({
    required String itemId,
    required String photoId,
    required Uint8List bytes,
  }) async {
    final fileName = '$photoId.jpg';
    final path = _resolve(await _root(), [itemId, fileName]);
    await Directory(p.dirname(path)).create(recursive: true);
    await File(path).writeAsBytes(bytes, flush: true);
    return fileName;
  }

  /// File của một ảnh đã lưu (dùng để hiển thị).
  Future<File> fileFor(String itemId, String fileName) async =>
      File(_resolve(await _root(), [itemId, fileName]));

  Future<void> deletePhoto(String itemId, String fileName) async {
    final file = File(_resolve(await _root(), [itemId, fileName]));
    if (await file.exists()) await file.delete();
  }

  /// Xoá cả thư mục ảnh của hồ sơ (sau khi DB đã commit).
  Future<void> deleteItemDir(String itemId) async {
    final dir = Directory(_resolve(await _root(), [itemId]));
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}
