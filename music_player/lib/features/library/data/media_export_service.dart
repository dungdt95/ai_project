import 'package:flutter/services.dart';
import '../../../core/storage/app_dirs.dart';
import '../domain/export_naming.dart';
import '../domain/song.dart';

/// Lỗi chuyển file ra thư mục Music, [message] là câu tiếng Việt hiển thị được.
class MediaExportException implements Exception {
  const MediaExportException(this.message, {this.unsupported = false});
  final String message;

  /// Máy không hỗ trợ (Android < 10): lặp lại cho bài khác cũng vô ích.
  final bool unsupported;

  @override
  String toString() => message;
}

/// Gọi native chép file nhạc của app ra `Music/MusicPlayer/` (MediaStore).
/// Chỉ làm phần I/O; cập nhật thư viện/hàng đợi/xoá bản cũ do người gọi điều phối.
class MediaExportService {
  static const _channel = MethodChannel('music_player/media_export');

  /// `true` nếu [song] nằm trong thư mục riêng của app (mới đủ điều kiện chuyển).
  Future<bool> isExportable(Song song) async {
    final dir = await AppDirs.musicDir();
    return isAppOwnedFile(song.filePath, dir.path);
  }

  /// Chép [song] ra thư mục Music, trả đường dẫn tuyệt đối mới. Không đổi gì khác.
  Future<String> export(Song song) async {
    try {
      final path = await _channel.invokeMethod<String>('exportAudio', {
        'srcPath': song.filePath,
        'displayName': exportDisplayName(
            artist: song.artist, title: song.title, filePath: song.filePath),
        'mimeType': audioMimeType(song.filePath),
      });
      if (path == null || path.isEmpty) {
        throw const MediaExportException('Không lấy được đường dẫn file mới.');
      }
      return path;
    } on PlatformException catch (e) {
      if (e.code == 'UNSUPPORTED') {
        throw const MediaExportException(
            'Cần Android 10 trở lên để lưu ra thư mục Music.',
            unsupported: true);
      }
      throw MediaExportException(switch (e.code) {
        'SOURCE_MISSING' => 'Không tìm thấy file nhạc gốc.',
        _ => 'Không ghi được file ra thư mục Music. Hãy kiểm tra dung lượng trống.',
      });
    } on MissingPluginException {
      throw const MediaExportException(
          'Thiết bị này không hỗ trợ lưu ra thư mục Music.',
          unsupported: true);
    }
  }
}
