import '../models/video_topic.dart';

/// Kiểm tra chủ đề theo schema v1 (PLAN 9.2). Trả về danh sách lỗi tiếng Việt, rỗng = hợp lệ.
class TopicValidator {
  const TopicValidator._();

  static const int supportedSchemaVersion = 1;
  static const int minWords = 4;
  static const int maxWords = 30;
  static const int maxStickers = 4;

  static final _safeId = RegExp(r'^[a-z0-9_]{1,40}$');
  static final _driveLetter = RegExp(r'^[A-Za-z]:');

  static bool isSafeTopicId(String id) => _safeId.hasMatch(id);

  /// Đường dẫn tương đối an toàn: dùng `/`, không `..`, không tuyệt đối, không ký tự null.
  static bool isSafeRelativePath(String path) {
    if (path.isEmpty || path.trim().isEmpty) return false;
    if (path.contains('\u0000') || path.contains(r'\')) return false;
    if (path.startsWith('/') || _driveLetter.hasMatch(path)) return false;
    final segs = path.split('/');
    for (final s in segs) {
      if (s == '..' || s == '.' || s.isEmpty) return false;
    }
    return true;
  }

  /// Kiểm tra cấu trúc (không đụng tới hệ thống tệp).
  static List<String> validate(VideoTopic t) {
    final errors = <String>[];
    if (t.schemaVersion != supportedSchemaVersion) {
      errors.add(
        'Phiên bản gói (${t.schemaVersion}) chưa được hỗ trợ, cần phiên bản $supportedSchemaVersion.',
      );
    }
    if (!isSafeTopicId(t.id)) {
      errors.add(
        'Mã chủ đề "${t.id}" không hợp lệ (chỉ gồm a-z, 0-9, _ và tối đa 40 ký tự).',
      );
    }
    if (t.titleEn.trim().isEmpty) {
      errors.add('Thiếu tên tiếng Anh của chủ đề.');
    }
    _checkPath(errors, 'icon', t.icon);
    final video = t.video;
    if (video != null) _checkPath(errors, 'video', video);

    if (t.stickers.isEmpty || t.stickers.length > maxStickers) {
      errors.add(
        'Số sticker phải từ 1 đến $maxStickers (hiện có ${t.stickers.length}).',
      );
    }
    for (final s in t.stickers) {
      _checkPath(errors, 'sticker', s);
    }

    if (t.words.length < minWords || t.words.length > maxWords) {
      errors.add(
        'Số từ vựng phải từ $minWords đến $maxWords (hiện có ${t.words.length}).',
      );
    }
    final seen = <String>{};
    for (final w in t.words) {
      if (w.id.isEmpty) {
        errors.add('Có từ vựng thiếu mã (id).');
      } else if (!seen.add(w.id)) {
        errors.add('Mã từ vựng bị trùng: "${w.id}".');
      }
      if (w.text.trim().isEmpty) {
        errors.add('Từ vựng "${w.id}" có nội dung trống.');
      }
      _checkPath(errors, 'ảnh của "${w.id}"', w.image);
      final audio = w.audio;
      if (audio != null) _checkPath(errors, 'âm thanh của "${w.id}"', audio);
    }
    return errors;
  }

  /// Kiểm tra tệp tồn tại theo danh sách đường dẫn có trong gói ([availableFiles]).
  /// icon/ảnh/sticker bắt buộc có; video/âm thanh nếu khai báo thì phải có.
  static List<String> validateFiles(VideoTopic t, Set<String> availableFiles) {
    final errors = <String>[];
    void need(String label, String path) {
      if (!availableFiles.contains(path)) {
        errors.add('Thiếu tệp $label: $path');
      }
    }

    need('icon', t.icon);
    final video = t.video;
    if (video != null) need('video', video);
    for (final s in t.stickers) {
      need('sticker', s);
    }
    for (final w in t.words) {
      need('ảnh của "${w.id}"', w.image);
      final audio = w.audio;
      if (audio != null) need('âm thanh của "${w.id}"', audio);
    }
    return errors;
  }

  static void _checkPath(List<String> errors, String label, String path) {
    if (!isSafeRelativePath(path)) {
      errors.add('Đường dẫn $label không an toàn hoặc không hợp lệ: "$path".');
    }
  }
}
