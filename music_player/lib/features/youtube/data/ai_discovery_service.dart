import '../../../core/ai/ai_settings.dart';
import '../../../core/ai/gemini_client.dart';
import '../../library/domain/song.dart';

/// Một gợi ý bài hát mới từ AI để tìm & tải trên YouTube.
class AiSongSuggestion {
  const AiSongSuggestion({
    required this.title,
    required this.artist,
    required this.reason,
    required this.searchQuery,
  });

  final String title;
  final String artist;
  final String reason;
  final String searchQuery;
}

List<AiSongSuggestion> parseAiSuggestionsJson(dynamic decoded) {
  final rawList = decoded is List
      ? decoded
      : (decoded is Map && decoded['suggestions'] is List
          ? decoded['suggestions'] as List
          : null);
  if (rawList == null) {
    throw const AiException('AI không trả về danh sách gợi ý hợp lệ.');
  }

  final out = <AiSongSuggestion>[];
  for (final item in rawList) {
    if (item is! Map) continue;
    final title = item['title'];
    final artist = item['artist'];
    if (title is! String || title.trim().isEmpty) continue;
    final a = (artist is String && artist.trim().isNotEmpty)
        ? artist.trim()
        : '';
    final reason = item['reason'] is String ? (item['reason'] as String).trim() : '';
    final rawQuery = item['searchQuery'] ?? item['search_query'];
    final query = (rawQuery is String && rawQuery.trim().isNotEmpty)
        ? rawQuery.trim()
        : '${title.trim()} $a'.trim();
    out.add(AiSongSuggestion(
      title: title.trim(),
      artist: a,
      reason: reason,
      searchQuery: query,
    ));
  }
  if (out.isEmpty) {
    throw const AiException('AI không tìm được gợi ý bài hát mới.');
  }
  return out;
}

class AiDiscoveryService {
  AiDiscoveryService(this._client);
  final GeminiClient _client;

  Future<List<AiSongSuggestion>> recommend({
    required AiSettings settings,
    required List<Song> library,
    String? moodHint,
    int count = 8,
  }) async {
    final recent = [...library]
      ..sort((a, b) => b.addedAt.compareTo(a.addedAt));
    final sample = recent.take(50).toList();
    final existingText = sample
        .map((s) => '- ${s.title} (${s.artist})')
        .join('\n');

    final hint = (moodHint != null && moodHint.trim().isNotEmpty)
        ? 'Yêu cầu thêm từ người dùng: "${moodHint.trim()}".\n'
        : '';

    final prompt = '''
Dựa trên gu âm nhạc của người dùng qua các bài hát đã tải dưới đây, hãy gợi ý $count bài hát MỚI (KHÔNG trùng các bài đã có) có thể dễ dàng tìm thấy trên YouTube.
$hint
Các bài đã có trong thư viện:
${existingText.isEmpty ? '(Thư viện đang trống — hãy gợi ý các bài nhạc Việt/quốc tế chill nổi tiếng)' : existingText}

Trả về JSON đúng dạng:
{"suggestions": [{"title": "Tên bài", "artist": "Ca sĩ", "reason": "Lý do ngắn 1 câu tiếng Việt", "searchQuery": "Từ khoá tìm trên YouTube"}]}
''';

    final decoded = await _client.generateJson(
      settings: settings,
      prompt: prompt,
      systemInstruction:
          'Bạn là trợ lý khám phá âm nhạc am hiểu nhạc Việt và quốc tế. Luôn trả về JSON hợp lệ.',
      temperature: 0.7,
    );
    return parseAiSuggestionsJson(decoded);
  }
}
