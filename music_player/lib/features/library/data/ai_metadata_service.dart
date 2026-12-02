import '../../../core/ai/ai_settings.dart';
import '../../../core/ai/gemini_client.dart';
import '../domain/song.dart';

/// Kết quả chuẩn hoá metadata cho 1 bài hát.
class CleanedMetadata {
  const CleanedMetadata({
    required this.id,
    required this.title,
    required this.artist,
  });

  final String id;
  final String title;
  final String artist;
}

/// Parse kết quả chuẩn hoá hàng loạt từ Gemini JSON.
List<CleanedMetadata> parseAiMetadataBatchJson(
  dynamic decoded, {
  required Set<String> validIds,
}) {
  final rawList = decoded is List
      ? decoded
      : (decoded is Map && decoded['items'] is List
          ? decoded['items'] as List
          : null);
  if (rawList == null) {
    throw const AiException('AI không trả về danh sách metadata hợp lệ.');
  }

  final out = <CleanedMetadata>[];
  final seen = <String>{};
  for (final item in rawList) {
    if (item is! Map) continue;
    final id = item['id'];
    final title = item['title'];
    final artist = item['artist'];
    if (id is! String || !validIds.contains(id) || !seen.add(id)) continue;
    if (title is! String || title.trim().isEmpty) continue;
    final a = (artist is String && artist.trim().isNotEmpty)
        ? artist.trim()
        : 'Unknown';
    out.add(CleanedMetadata(id: id, title: title.trim(), artist: a));
  }
  return out;
}

class AiMetadataService {
  AiMetadataService(this._client);
  final GeminiClient _client;

  Future<({String title, String artist})> cleanSingle({
    required AiSettings settings,
    required String title,
    required String artist,
    Duration? timeout,
  }) async {
    final prompt = '''
Chuẩn hoá tên bài hát và tên nghệ sĩ từ tiêu đề YouTube/file nhạc sau:
- Tiêu đề hiện tại: "$title"
- Nghệ sĩ/Kênh hiện tại: "$artist"

Quy tắc:
- Bỏ rác như Official MV, Lyrics Video, Audio, 4K, tên kênh reup, hashtag, phần sau dấu |.
- GIỮ LẠI bản phối có nghĩa trong ngoặc nếu có: (Lofi), (Live), (Acoustic), (Remix), (Cover).
- Tách đúng tên bài và tên ca sĩ (nếu nhiều ca sĩ ngăn bằng dấu phẩy hoặc "x").
- Trả về JSON: {"title": "...", "artist": "..."}
''';

    final decoded = await _client.generateJson(
      settings: settings,
      prompt: prompt,
      systemInstruction:
          'Bạn là chuyên gia chuẩn hoá metadata nhạc Việt & quốc tế. Trả về JSON hợp lệ.',
      temperature: 0.1,
      timeout: timeout,
    );
    if (decoded is! Map) {
      throw const AiException('AI không trả về JSON metadata hợp lệ.');
    }
    final t = decoded['title'];
    final a = decoded['artist'];
    if (t is! String || t.trim().isEmpty) {
      throw const AiException('AI không trích xuất được tên bài hát.');
    }
    return (
      title: t.trim(),
      artist: (a is String && a.trim().isNotEmpty) ? a.trim() : artist.trim(),
    );
  }

  /// Chuẩn hoá tối đa 25 bài trong 1 request để tiết kiệm hạn mức API.
  Future<List<CleanedMetadata>> cleanBatch({
    required AiSettings settings,
    required List<Song> songs,
  }) async {
    if (songs.isEmpty) return const [];
    final batch = songs.take(25).toList();
    final input = batch
        .map((s) =>
            '{"id":"${_esc(s.id)}","title":"${_esc(s.title)}","artist":"${_esc(s.artist)}"}')
        .join(',\n');

    final prompt = '''
Chuẩn hoá tên bài hát và nghệ sĩ cho danh sách sau.
Quy tắc:
- Bỏ rác (Official MV, Lyrics, Audio, 4K, tên kênh reup, hashtag, phần sau dấu |).
- Giữ lại bản phối có nghĩa trong ngoặc nếu có: (Lofi), (Live), (Acoustic), (Remix).
- Giữ nguyên đúng "id" của từng bài.

Danh sách:
[$input]

Trả về JSON: {"items": [{"id": "...", "title": "...", "artist": "..."}]}
''';

    final decoded = await _client.generateJson(
      settings: settings,
      prompt: prompt,
      systemInstruction:
          'Bạn là chuyên gia chuẩn hoá metadata âm nhạc. Luôn trả về JSON hợp lệ.',
      temperature: 0.1,
    );
    return parseAiMetadataBatchJson(
      decoded,
      validIds: {for (final s in batch) s.id},
    );
  }

  static String _esc(String s) =>
      s.replaceAll('\\', '\\\\').replaceAll('"', '\\"').replaceAll('\n', ' ');
}
