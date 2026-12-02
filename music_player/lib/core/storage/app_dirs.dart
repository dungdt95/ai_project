import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Các thư mục do app quản lý, gom một chỗ để mọi nơi dùng cùng một đường dẫn.
class AppDirs {
  const AppDirs._();

  /// Nhạc do app tạo/nhập. Dùng thư mục file ngoài riêng của app: không cần
  /// quyền lưu trữ và luôn ghi được (thư mục Music công cộng bị Scoped Storage chặn).
  static Future<Directory> musicDir() async {
    final base = await getExternalStorageDirectory() ??
        await getApplicationDocumentsDirectory();
    return _ensure(Directory(p.join(base.path, 'MusicPlayer')));
  }

  /// File người dùng chọn tay được sao chép vào đây (file_picker chỉ trả bản trong cache).
  static Future<Directory> importedDir() async {
    final music = await musicDir();
    return _ensure(Directory(p.join(music.path, 'imported')));
  }

  /// Ảnh bìa: nằm ngoài cache để hệ thống không tự dọn mất.
  static Future<Directory> artworkDir() async {
    final base = await getApplicationSupportDirectory();
    return _ensure(Directory(p.join(base.path, 'artworks')));
  }

  static Future<Directory> _ensure(Directory dir) async {
    if (!dir.existsSync()) await dir.create(recursive: true);
    return dir;
  }
}

/// `true` nếu [filePath] nằm bên trong [dirPath] (so sánh theo thành phần đường
/// dẫn, nên `/MusicPlayerX/a` không tính là nằm trong `/MusicPlayer`).
bool isAppOwnedFile(String filePath, String dirPath) =>
    p.isWithin(p.normalize(dirPath), p.normalize(filePath));
