import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:path/path.dart' as p;

import '../domain/logic/topic_validator.dart';
import '../domain/models/video_topic.dart';

/// Đổi đường dẫn tương đối trong chủ đề thành [MediaSource] (asset hoặc tệp).
class MediaResolver {
  const MediaResolver();

  /// Ném [FormatException] nếu đường dẫn không an toàn hoặc chủ đề gói thiếu thư mục gốc.
  MediaSource resolve(VideoTopic topic, String rel) {
    if (!TopicValidator.isSafeRelativePath(rel)) {
      throw FormatException('Đường dẫn không an toàn: "$rel"');
    }
    switch (topic.origin) {
      case TopicOrigin.builtIn:
        return AssetMedia('assets/$rel');
      case TopicOrigin.pack:
        final base = topic.baseDir;
        if (base == null) {
          throw const FormatException('Gói chưa có thư mục gốc.');
        }
        final full = p.normalize(p.join(base, rel));
        if (!p.isWithin(base, full)) {
          throw FormatException('Đường dẫn nằm ngoài gói: "$rel"');
        }
        return FileMedia(full);
    }
  }

  MediaSource? tryResolve(VideoTopic topic, String? rel) {
    if (rel == null) return null;
    try {
      return resolve(topic, rel);
    } on FormatException {
      return null;
    }
  }

  MediaSource? video(VideoTopic t) => tryResolve(t, t.video);
  MediaSource? icon(VideoTopic t) => tryResolve(t, t.icon);
  MediaSource? wordImage(VideoTopic t, TopicWord w) => tryResolve(t, w.image);
  MediaSource? wordAudio(VideoTopic t, TopicWord w) => tryResolve(t, w.audio);

  /// Danh sách sticker đã giải quyết (bỏ qua đường dẫn lỗi).
  List<MediaSource> stickers(VideoTopic t) => [
    for (final s in t.stickers) ?tryResolve(t, s),
  ];

  /// Q18: UI chỉ dùng ImageProvider này, không tự đụng tới File.
  ImageProvider? imageProvider(MediaSource? source) => switch (source) {
    AssetMedia(:final assetPath) => AssetImage(assetPath),
    FileMedia(:final filePath) => FileImage(File(filePath)),
    null => null,
  };
}
