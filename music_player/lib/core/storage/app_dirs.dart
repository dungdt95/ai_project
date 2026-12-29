import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Các thư mục do app quản lý, gom một chỗ để mọi nơi dùng cùng một đường dẫn.
class AppDirs {
  const AppDirs._();

  /// Nhạc do app tạo/nhập. Trên Android dùng thư mục file ngoài riêng của app
  /// để không cần quyền lưu trữ; trên Windows/Desktop dùng Documents/MusicPlayer.
  static Future<Directory> musicDir() async {
    final Directory base;
    if (Platform.isAndroid) {
      base = await getExternalStorageDirectory() ??
          await getApplicationDocumentsDirectory();
    } else {
      base = await getApplicationDocumentsDirectory();
    }
    return _ensure(Directory(p.join(base.path, 'MusicPlayer')));
  }

  /// File người dùng chọn tay được sao chép vào đây (file_picker chỉ trả bản trong cache).
  static Future<Directory> importedDir() async {
    final music = await musicDir();
    return _ensure(Directory(p.join(music.path, 'imported')));
  }

  /// Nhạc nhận được qua tính năng đồng bộ Wi-Fi / LAN giữa PC và Mobile.
  static Future<Directory> syncedDir() async {
    final music = await musicDir();
    return _ensure(Directory(p.join(music.path, 'synced')));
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
