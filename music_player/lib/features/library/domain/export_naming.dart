import 'package:path/path.dart' as p;

final _forbidden = RegExp(r'[\\/:*?"<>|\x00-\x1F]');

/// Tên file hiển thị khi chuyển ra thư mục Music: `"<artist> - <title>.<ext>"`,
/// đã bỏ ký tự cấm. Nghệ sĩ trống/"Unknown" thì chỉ dùng tên bài.
String exportDisplayName({
  required String artist,
  required String title,
  required String filePath,
}) {
  String clean(String s) =>
      s.replaceAll(_forbidden, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  final a = clean(artist);
  var t = clean(title);
  if (t.isEmpty) t = clean(p.basenameWithoutExtension(filePath));
  if (t.isEmpty) t = 'Bai hat';
  var base = (a.isEmpty || a.toLowerCase() == 'unknown') ? t : '$a - $t';
  if (base.length > 120) base = base.substring(0, 120).trim();
  // Tên không được kết thúc bằng dấu chấm (Android/MediaStore có thể từ chối).
  base = base.replaceAll(RegExp(r'\.+$'), '').trim();
  if (base.isEmpty) base = 'Bai hat';
  final ext = p.extension(filePath).toLowerCase();
  return '$base${ext.isEmpty ? '.m4a' : ext}';
}

/// MIME của file nhạc theo đuôi; đuôi lạ dùng `audio/mpeg` (MediaStore vẫn nhận là audio).
String audioMimeType(String filePath) => switch (p.extension(filePath).toLowerCase()) {
      '.m4a' || '.mp4' => 'audio/mp4',
      '.aac' => 'audio/aac',
      '.webm' => 'audio/webm',
      '.opus' => 'audio/opus',
      '.ogg' => 'audio/ogg',
      '.flac' => 'audio/flac',
      '.wav' => 'audio/wav',
      _ => 'audio/mpeg',
    };
