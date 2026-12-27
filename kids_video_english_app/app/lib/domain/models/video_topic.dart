/// Nguồn của một tệp media: nằm trong asset của app hoặc là tệp trên đĩa (gói đã nạp).
sealed class MediaSource {
  const MediaSource();
}

class AssetMedia extends MediaSource {
  const AssetMedia(this.assetPath);
  final String assetPath;

  @override
  bool operator ==(Object other) =>
      other is AssetMedia && other.assetPath == assetPath;

  @override
  int get hashCode => Object.hash('asset', assetPath);

  @override
  String toString() => 'AssetMedia($assetPath)';
}

class FileMedia extends MediaSource {
  const FileMedia(this.filePath);
  final String filePath;

  @override
  bool operator ==(Object other) =>
      other is FileMedia && other.filePath == filePath;

  @override
  int get hashCode => Object.hash('file', filePath);

  @override
  String toString() => 'FileMedia($filePath)';
}

/// Chủ đề đến từ đâu: đóng gói sẵn trong app hay nạp từ gói `.kvpack`.
enum TopicOrigin { builtIn, pack }

/// Một từ vựng trong chủ đề. Mọi đường dẫn là tương đối so với gốc của chủ đề.
class TopicWord {
  const TopicWord({
    required this.id,
    required this.text,
    required this.vi,
    required this.image,
    this.audio,
  });

  final String id;
  final String text;
  final String vi;
  final String image;
  final String? audio;

  factory TopicWord.fromJson(Object? json) {
    if (json is! Map) {
      throw const FormatException('Mỗi từ vựng phải là một đối tượng.');
    }
    return TopicWord(
      id: _reqString(json, 'id'),
      text: _reqString(json, 'text'),
      vi: _optString(json, 'vi') ?? '',
      image: _reqString(json, 'image'),
      audio: _optString(json, 'audio'),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TopicWord &&
      other.id == id &&
      other.text == text &&
      other.vi == vi &&
      other.image == image &&
      other.audio == audio;

  @override
  int get hashCode => Object.hash(id, text, vi, image, audio);

  @override
  String toString() => 'TopicWord($id)';
}

/// Chủ đề học (video + từ vựng + sticker), schema v1.
class VideoTopic {
  const VideoTopic({
    required this.schemaVersion,
    required this.id,
    required this.order,
    required this.titleEn,
    required this.titleVi,
    required this.icon,
    required this.stickers,
    required this.words,
    this.video,
    this.origin = TopicOrigin.builtIn,
    this.baseDir,
  });

  final int schemaVersion;
  final String id;
  final int order;
  final String titleEn;
  final String titleVi;
  final String icon;
  final String? video;
  final List<String> stickers;
  final List<TopicWord> words;
  final TopicOrigin origin;

  /// Thư mục gốc trên đĩa (chỉ với chủ đề từ gói); built-in thì null (gốc là `assets/`).
  final String? baseDir;

  /// Bỏ qua field lạ; ném [FormatException] khi thiếu field bắt buộc hoặc sai kiểu.
  factory VideoTopic.fromJson(
    Object? json, {
    TopicOrigin origin = TopicOrigin.builtIn,
    String? baseDir,
  }) {
    if (json is! Map) {
      throw const FormatException('topic.json phải là một đối tượng JSON.');
    }
    final rawStickers = json['stickers'];
    if (rawStickers is! List) {
      throw const FormatException('Trường "stickers" phải là một danh sách.');
    }
    final stickers = <String>[];
    for (final s in rawStickers) {
      if (s is! String) {
        throw const FormatException('Mỗi sticker phải là một chuỗi đường dẫn.');
      }
      stickers.add(s);
    }
    final rawWords = json['words'];
    if (rawWords is! List) {
      throw const FormatException('Trường "words" phải là một danh sách.');
    }
    return VideoTopic(
      schemaVersion: _reqInt(json, 'schema_version'),
      id: _reqString(json, 'id'),
      order: _reqInt(json, 'order'),
      titleEn: _reqString(json, 'title_en'),
      titleVi: _optString(json, 'title_vi') ?? '',
      icon: _reqString(json, 'icon'),
      video: _optString(json, 'video'),
      stickers: List.unmodifiable(stickers),
      words: List.unmodifiable(rawWords.map(TopicWord.fromJson)),
      origin: origin,
      baseDir: baseDir,
    );
  }

  @override
  String toString() => 'VideoTopic($id, ${origin.name})';
}

String _reqString(Map json, String key) {
  final v = json[key];
  if (v is! String) {
    throw FormatException('Trường "$key" phải là chuỗi.');
  }
  return v;
}

String? _optString(Map json, String key) {
  final v = json[key];
  if (v == null) return null;
  if (v is! String) {
    throw FormatException('Trường "$key" phải là chuỗi.');
  }
  return v;
}

int _reqInt(Map json, String key) {
  final v = json[key];
  if (v is int) return v;
  if (v is double && v == v.truncateToDouble()) return v.toInt();
  throw FormatException('Trường "$key" phải là số nguyên.');
}
