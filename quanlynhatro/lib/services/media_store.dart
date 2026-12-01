import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Lưu ảnh dưới `<AppDocs>/media/`. Đường dẫn trả về/lưu DB luôn là
/// TƯƠNG ĐỐI so với `<AppDocs>` và bắt đầu bằng `media/`
/// (vd `media/meters/2026_12/r12_elec.jpg`), dùng dấu `/`.
class MediaStore {
  static const String folder = 'media';

  /// Thư mục gốc `<AppDocs>`; null = lấy từ path_provider. Test truyền vào.
  final Directory? _rootOverride;
  Directory? _root;

  MediaStore({Directory? root}) : _rootOverride = root;

  /// Bản dùng chung của app. Không final để test thay bằng thư mục tạm.
  static MediaStore instance = MediaStore();

  Future<Directory> _docs() async {
    _root ??= _rootOverride ?? await getApplicationDocumentsDirectory();
    return _root!;
  }

  /// Ghi [bytes] vào `media/<relDir>/<fileName>` (mặc định tên theo thời gian).
  /// Trả đường dẫn tương đối.
  Future<String> saveImage(Uint8List bytes, String relDir,
      {String? fileName, String ext = 'jpg'}) async {
    final dir = _cleanSegments(relDir);
    final name = fileName ??
        '${DateTime.now().microsecondsSinceEpoch}.$ext';
    if (name.contains('/') || name.contains(r'\') || name.contains('..')) {
      throw ArgumentError('Tên file không hợp lệ');
    }
    final rel = [folder, if (dir.isNotEmpty) dir, name].join('/');
    final file = await resolve(rel);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return rel;
  }

  /// Đổi đường dẫn tương đối thành File tuyệt đối. Ném lỗi nếu thoát khỏi media/.
  Future<File> resolve(String rel) async {
    if (!isSafeRelativePath(rel) || !rel.startsWith('$folder/')) {
      throw ArgumentError('Đường dẫn ảnh không hợp lệ');
    }
    final docs = await _docs();
    return File(p.joinAll([docs.path, ...rel.split('/')]));
  }

  Future<bool> exists(String rel) async {
    try {
      return await (await resolve(rel)).exists();
    } catch (_) {
      return false;
    }
  }

  Future<void> delete(String rel) async {
    try {
      final f = await resolve(rel);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  /// Đường dẫn tương đối an toàn: không rỗng, không tuyệt đối, không có `..`.
  static bool isSafeRelativePath(String rel) {
    if (rel.isEmpty) return false;
    final norm = rel.replaceAll(r'\', '/');
    if (norm.startsWith('/') || RegExp(r'^[A-Za-z]:').hasMatch(norm)) {
      return false;
    }
    return !norm.split('/').any((s) => s == '..');
  }

  String _cleanSegments(String relDir) {
    final norm = relDir.replaceAll(r'\', '/');
    final segs = norm.split('/').where((s) => s.isNotEmpty).toList();
    if (segs.any((s) => s == '..') || RegExp(r'^[A-Za-z]:').hasMatch(norm)) {
      throw ArgumentError('Thư mục ảnh không hợp lệ');
    }
    return segs.join('/');
  }
}
