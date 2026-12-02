import '../../../core/ai/ai_settings.dart';
import '../../../core/ai/gemini_client.dart';
import '../domain/song.dart';

/// Kết quả gợi ý Playlist thông minh từ AI.
class AiPlaylistDraft {
  const AiPlaylistDraft({
    required this.name,
    required this.reason,
    required this.songIds,
  });

  final String name;
  final String reason;
  final List<String> songIds;
}

/// Parse & lọc danh sách `songIds` chỉ giữ các ID thật sự tồn tại trong thư viện.
AiPlaylistDraft parseAiPlaylistJson(
  dynamic decoded, {
  required Set<String> validSongIds,
  String fallbackName = 'Playlist AI',
}) {
  if (decoded is! Map) {
    throw const AiException('AI không trả về cấu trúc playlist hợp lệ.');
  }
  final rawName = decoded['name'];
  final rawReason = decoded['reason'] ?? decoded['description'];
  final rawIds = decoded['songIds'] ?? decoded['song_ids'];
  if (rawIds is! List) {
    throw const AiException('AI không trả về danh sách bài hát cho playlist.');
  }

  final seen = <String>{};
  final ids = <String>[];
  for (final item in rawIds) {
    if (item is String && validSongIds.contains(item) && seen.add(item)) {
      ids.add(item);
    }
  }
  if (ids.isEmpty) {
    throw const AiException(
        'Không tìm thấy bài hát phù hợp với tâm trạng này trong thư viện của bạn.');
  }

  final name = (rawName is String && rawName.trim().isNotEmpty)
      ? rawName.trim()
      : fallbackName;
  final reason = rawReason is String ? rawReason.trim() : '';
  return AiPlaylistDraft(name: name, reason: reason, songIds: ids);
}

class AiPlaylistService {
  AiPlaylistService(this._client);
  final GeminiClient _client;

  Future<AiPlaylistDraft> generatePlaylist({
    required AiSettings settings,
    required String moodPrompt,
    required List<Song> library,
    int maxSongs = 20,
  }) async {
    if (library.isEmpty) {
      throw const AiException('Thư viện chưa có bài hát nào để tạo playlist.');
    }
    final pool = library.take(300).toList();
    final catalog = pool
        .map((s) => '{"id":"${_esc(s.id)}","title":"${_esc(s.title)}","artist":"${_esc(s.artist)}"}')
        .join(',\n');

    final prompt = '''
Người dùng muốn tạo một playlist nhạc từ thư viện cá nhân với yêu cầu: "$moodPrompt".
Chọn tối đa $maxSongs bài phù hợp nhất TỪ DANH SÁCH DƯỚI ĐÂY (chỉ dùng đúng "id" có trong danh sách, không tự bịa id mới).

Danh sách thư viện:
[$catalog]

Trả về JSON đúng dạng:
{"name": "Tên playlist ngắn gọn tiếng Việt", "reason": "1 câu mô tả ngắn", "songIds": ["id1", "id2"]}
''';

    final decoded = await _client.generateJson(
      settings: settings,
      prompt: prompt,
      systemInstruction:
          'Bạn là biên tập viên âm nhạc. Luôn trả về JSON hợp lệ không kèm giải thích.',
      temperature: 0.4,
    );

    return parseAiPlaylistJson(
      decoded,
      validSongIds: {for (final s in pool) s.id},
      fallbackName: moodPrompt.trim(),
    );
  }

  static String _esc(String s) =>
      s.replaceAll('\\', '\\\\').replaceAll('"', '\\"').replaceAll('\n', ' ');
}
