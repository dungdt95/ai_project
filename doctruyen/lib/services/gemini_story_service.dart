import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../domain/ai/story_bible.dart';
import '../domain/models/book.dart';

/// Lỗi khi gọi Gemini API (thông điệp tiếng Việt hiển thị được cho người dùng).
class GeminiException implements Exception {
  const GeminiException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Kết quả AI tạo dàn ý có cấu trúc cho truyện mới.
class StoryOutlineResult {
  const StoryOutlineResult({
    required this.title,
    required this.bible,
  });

  final String title;
  final StoryBible bible;
}

/// Gọi Google Gemini REST API (không cần SDK ngoài, hỗ trợ SSE streaming).
class GeminiStoryService {
  GeminiStoryService({
    http.Client? client,
    this.timeout = const Duration(seconds: 90),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final Duration timeout;

  static const String defaultModel = 'gemini-flash-lite-latest';

  static const List<({String id, String label, String desc})> presetModels = [
    (
      id: 'gemini-flash-lite-latest',
      label: 'Flash Lite Latest',
      desc: 'Mặc định: nhanh, nhẹ, giới hạn miễn phí cao',
    ),
    (
      id: 'gemini-flash-latest',
      label: 'Flash Latest',
      desc: 'Cân bằng tốc độ và chất lượng văn phong',
    ),
    (
      id: 'gemini-pro-latest',
      label: 'Pro Latest',
      desc: 'Văn phong sâu, logic mạch truyện chặt',
    ),
  ];

  static const String _writerSystemPrompt = '''
Bạn là một tiểu thuyết gia tiếng Việt giàu kinh nghiệm, chuyên viết truyện chữ hấp dẫn, giàu cảm xúc và giữ vững tính nhất quán về nhân vật, bối cảnh, hệ thống sức mạnh/quy tắc thế giới.

Quy tắc bắt buộc:
- Đối chiếu chặt chẽ với BỐI CẢNH, THIẾT LẬP NHÂN VẬT, DÀN Ý và TÓM TẮT ĐÃ VIẾT của riêng bộ truyện này; tuyệt đối không tự bịa sai tên, tính cách, quan hệ hay quy tắc thế giới đã thiết lập.
- Viết bằng tiếng Việt tự nhiên, mượt mà, giàu hình ảnh, đối thoại có hồn; tránh văn dịch máy móc hoặc lặp từ.
- Định dạng Markdown sạch: dòng đầu tiên LUÔN là tiêu đề chương dạng `# Chương <số>: <Tên chương hấp dẫn>`, tiếp theo là các đoạn văn cách nhau bằng một dòng trống.
- Không thêm lời bình, không mở đầu kiểu "Dưới đây là chương...", không kết thúc kiểu "Hy vọng bạn thích...". Chỉ xuất trực tiếp nội dung chương truyện.
''';

  /// Kiểm tra nhanh API key và model có hoạt động không.
  Future<void> testConnection({
    required String apiKey,
    required String model,
  }) async {
    _requireKey(apiKey);
    await _generateText(
      apiKey: apiKey,
      model: model,
      prompt: 'Chỉ trả lời đúng một từ: OK',
      maxOutputTokens: 16,
    );
  }

  /// Từ ý tưởng ngắn -> gợi ý Tên truyện + Hồ sơ truyện tách 3 mục
  /// (Bối cảnh, Thiết lập nhân vật, Dàn ý).
  Future<StoryOutlineResult> generateOutline({
    required String apiKey,
    required String model,
    required String idea,
    required String style,
  }) async {
    _requireKey(apiKey);
    final prompt = '''
Hãy xây dựng hồ sơ khung cho một bộ truyện chữ tiếng Việt dựa trên thông tin sau:
- Thể loại / Phong cách: ${style.trim().isEmpty ? 'Tự do, cuốn hút' : style.trim()}
- Ý tưởng ban đầu: ${idea.trim()}

Hãy trả về đúng theo 4 tiêu đề sau (giữ nguyên tên tiêu đề, không thêm lời giải thích ngoài lề):
[TÊN TRUYỆN]
<một tên truyện tiếng Việt thật cuốn hút>

[BỐI CẢNH]
<mô tả thế giới quan, thời đại, địa danh chính, hệ thống sức mạnh/quy tắc thế giới nếu có>

[NHÂN VẬT]
<liệt kê nhân vật chính, nhân vật phụ, phản diện chính: tên, ngoại hình/tính cách nổi bật, mục tiêu, mối quan hệ>

[DÀN Ý]
<xung đột trung tâm và dàn ý 3–5 hồi/giai đoạn chính từ mở đầu đến cao trào và kết thúc>
''';
    final raw = await _generateText(
      apiKey: apiKey,
      model: model,
      prompt: prompt,
      temperature: 0.9,
      maxOutputTokens: 2560,
    );
    return parseOutlineResponse(raw, fallbackIdea: idea);
  }

  /// Chỉnh sửa lại Hồ sơ truyện (Tên truyện, Bối cảnh, Nhân vật, Dàn ý) theo góp ý
  /// của người dùng; luôn giữ nguyên Ý tưởng gốc và Tóm tắt các chương đã viết.
  Future<StoryOutlineResult> refineOutline({
    required String apiKey,
    required String model,
    required String currentTitle,
    required StoryBible currentBible,
    required String style,
    required String feedback,
  }) async {
    _requireKey(apiKey);
    final prompt = buildRefineOutlinePrompt(
      currentTitle: currentTitle,
      currentBible: currentBible,
      style: style,
      feedback: feedback,
    );
    final raw = await _generateText(
      apiKey: apiKey,
      model: model,
      prompt: prompt,
      temperature: 0.8,
      maxOutputTokens: 2560,
    );
    final parsed = parseOutlineResponse(
      raw,
      fallbackIdea: currentTitle.isEmpty ? currentBible.idea : currentTitle,
    );
    final nextBible = currentBible.appendFeedback(feedback);
    return StoryOutlineResult(
      title: parsed.title,
      bible: parsed.bible.copyWith(
        idea: nextBible.idea,
        summary: currentBible.summary,
      ),
    );
  }

  /// Xây dựng prompt sửa hồ sơ truyện theo góp ý (tách riêng để kiểm thử).
  static String buildRefineOutlinePrompt({
    required String currentTitle,
    required StoryBible currentBible,
    required String style,
    required String feedback,
  }) {
    final buf = StringBuffer()
      ..writeln(
        'Dưới đây là hồ sơ hiện tại của một bộ truyện chữ tiếng Việt:',
      )
      ..writeln('- Tên truyện hiện tại: ${currentTitle.trim()}')
      ..writeln(
        '- Thể loại / Phong cách: ${style.trim().isEmpty ? 'Tự do' : style.trim()}',
      );
    if (currentBible.idea.trim().isNotEmpty) {
      buf.writeln('- Ý tưởng gốc: ${currentBible.idea.trim()}');
    }
    buf
      ..writeln()
      ..writeln('[BỐI CẢNH HIỆN TẠI]')
      ..writeln(currentBible.setting.trim())
      ..writeln()
      ..writeln('[NHÂN VẬT HIỆN TẠI]')
      ..writeln(currentBible.characters.trim())
      ..writeln()
      ..writeln('[DÀN Ý HIỆN TẠI]')
      ..writeln(currentBible.outline.trim())
      ..writeln()
      ..writeln('=== GÓP Ý / YÊU CẦU CHỈNH SỬA CỦA TÁC GIẢ ===')
      ..writeln(feedback.trim())
      ..writeln()
      ..writeln(
        'Hãy cập nhật lại hồ sơ truyện theo đúng góp ý trên. Giữ nguyên những phần không cần thay đổi và đảm bảo Bối cảnh, Nhân vật, Dàn ý khớp logic với nhau.',
      )
      ..writeln(
        'Trả về đúng 4 tiêu đề sau (giữ nguyên tên tiêu đề, không thêm lời bình ngoài lề):',
      )
      ..writeln('[TÊN TRUYỆN]')
      ..writeln('<tên truyện>')
      ..writeln()
      ..writeln('[BỐI CẢNH]')
      ..writeln('<bối cảnh đã cập nhật>')
      ..writeln()
      ..writeln('[NHÂN VẬT]')
      ..writeln('<thiết lập nhân vật đã cập nhật>')
      ..writeln()
      ..writeln('[DÀN Ý]')
      ..writeln('<dàn ý cốt truyện đã cập nhật>');
    return buf.toString();
  }

  /// Tách tên truyện và 3 mục hồ sơ truyện từ kết quả `generateOutline`.
  static StoryOutlineResult parseOutlineResponse(
    String raw, {
    String fallbackIdea = '',
  }) {
    final text = raw.replaceAll('\r\n', '\n').trim();

    String section(String tag, List<String> nextTags) {
      final endPattern = nextTags.isEmpty
          ? r'$'
          : '(?=${nextTags.map((t) => '\\[$t\\]').join('|')}|\\z)';
      final m = RegExp(
        '\\[$tag\\]\\s*([\\s\\S]*?)$endPattern',
        caseSensitive: false,
      ).firstMatch(text);
      return m?.group(1)?.trim() ?? '';
    }

    var title = section('TÊN TRUYỆN', ['BỐI CẢNH', 'NHÂN VẬT', 'DÀN Ý']);
    if (title.isEmpty) {
      final fallback = RegExp(
        r'T[ÊE]N\s+TRUY[ỆE]N\s*:\s*(.+)',
        caseSensitive: false,
      ).firstMatch(text);
      title = fallback?.group(1)?.trim() ?? '';
    }
    title = title
        .split('\n')
        .first
        .replaceAll(RegExp(r'^[*#"\s]+|[*#"\s]+$'), '');
    if (title.isEmpty) {
      final cleanIdea = fallbackIdea.trim();
      title = cleanIdea.length > 40
          ? '${cleanIdea.substring(0, 40)}...'
          : (cleanIdea.isEmpty ? 'Truyện AI mới' : cleanIdea);
    }

    final setting = section('BỐI CẢNH', ['NHÂN VẬT', 'DÀN Ý']);
    final characters = section('NHÂN VẬT', ['DÀN Ý']);
    var outline = section('DÀN Ý', const []);
    if (setting.isEmpty && characters.isEmpty && outline.isEmpty) {
      outline = text;
    }

    return StoryOutlineResult(
      title: title,
      bible: StoryBible(
        setting: setting,
        characters: characters,
        outline: outline,
      ),
    );
  }

  /// Xây dựng prompt viết tiếp chương mới (cô lập hoàn toàn cho từng bộ truyện,
  /// tách rõ Bối cảnh / Nhân vật / Dàn ý / Tóm tắt đã viết / Các chương gần nhất).
  static String buildChapterPrompt({
    required String bookTitle,
    required StoryBible bible,
    required String style,
    required List<Chapter> recentChapters,
    required int chapterNumber,
    required String userDirection,
    required int targetWords,
  }) {
    final buf = StringBuffer()..writeln('Tên bộ truyện: $bookTitle');
    if (style.trim().isNotEmpty) {
      buf.writeln('Thể loại / Phong cách: ${style.trim()}');
    }
    if (bible.idea.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln('=== Ý TƯỞNG GỐC ===')
        ..writeln(bible.idea.trim());
    }
    if (bible.setting.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln('=== BỐI CẢNH & THẾ GIỚI QUAN ===')
        ..writeln(bible.setting.trim());
    }
    if (bible.characters.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln('=== THIẾT LẬP NHÂN VẬT ===')
        ..writeln(bible.characters.trim());
    }
    if (bible.outline.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln('=== DÀN Ý CỐT TRUYỆN ===')
        ..writeln(bible.outline.trim());
    }
    if (bible.summary.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln('=== TÓM TẮT CÁC CHƯƠNG ĐÃ VIẾT ===')
        ..writeln(bible.summary.trim());
    }
    if (recentChapters.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('=== NỘI DUNG CÁC CHƯƠNG GẦN NHẤT (ĐỂ NỐI MẠCH TRUYỆN) ===');
      for (final c in recentChapters) {
        final content = c.content.trim();
        final excerpt = content.length > 6000
            ? '...\n${content.substring(content.length - 6000)}'
            : content;
        buf
          ..writeln()
          ..writeln('--- ${c.title} ---')
          ..writeln(excerpt);
      }
    }
    buf
      ..writeln()
      ..writeln('=== YÊU CẦU VIẾT CHƯƠNG $chapterNumber ===')
      ..writeln(
        '- Đối chiếu kỹ với BỐI CẢNH, THIẾT LẬP NHÂN VẬT và DÀN Ý ở trên trước khi viết.',
      )
      ..writeln(
        '- Viết trọn vẹn Chương $chapterNumber với độ dài khoảng $targetWords từ.',
      )
      ..writeln(
        '- Dòng đầu tiên bắt buộc là tiêu đề dạng `# Chương $chapterNumber: <Tên chương>`.',
      )
      ..writeln(
        '- Nối tiếp tự nhiên từ diễn biến trước (nếu có), có cao trào hoặc điểm gợi mở hấp dẫn ở cuối chương.',
      );
    if (userDirection.trim().isNotEmpty) {
      buf.writeln(
        '- Hướng diễn biến người dùng mong muốn: ${userDirection.trim()}',
      );
    }
    return buf.toString();
  }

  /// Stream trực tiếp nội dung chương mới theo thời gian thực (SSE).
  Stream<String> streamChapter({
    required String apiKey,
    required String model,
    required String bookTitle,
    required StoryBible bible,
    required String style,
    required List<Chapter> recentChapters,
    required int chapterNumber,
    required String userDirection,
    required int targetWords,
  }) async* {
    _requireKey(apiKey);
    final prompt = buildChapterPrompt(
      bookTitle: bookTitle,
      bible: bible,
      style: style,
      recentChapters: recentChapters,
      chapterNumber: chapterNumber,
      userDirection: userDirection,
      targetWords: targetWords,
    );

    final uri = Uri.https(
      'generativelanguage.googleapis.com',
      '/v1beta/models/${model.trim().isEmpty ? defaultModel : model.trim()}:streamGenerateContent',
      {'alt': 'sse'},
    );
    final req = http.Request('POST', uri)
      ..headers['Content-Type'] = 'application/json'
      ..headers['x-goog-api-key'] = apiKey.trim()
      ..body = jsonEncode({
        'systemInstruction': {
          'parts': [
            {'text': _writerSystemPrompt},
          ],
        },
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': prompt},
            ],
          },
        ],
        'generationConfig': {
          'temperature': 0.85,
          'topP': 0.95,
          'maxOutputTokens': (targetWords * 2.5).round().clamp(2048, 8192),
        },
      });

    final http.StreamedResponse response;
    try {
      response = await _client.send(req).timeout(timeout);
    } on SocketException {
      throw const GeminiException(
        'Không có kết nối mạng tới Gemini. Kiểm tra internet rồi thử lại.',
      );
    } on TimeoutException {
      throw const GeminiException(
        'Gemini phản hồi quá lâu (hết thời gian chờ). Hãy thử lại.',
      );
    } on http.ClientException catch (e) {
      throw GeminiException('Lỗi kết nối Gemini: ${e.message}');
    }

    if (response.statusCode != 200) {
      final body = await response.stream.bytesToString();
      throw _mapHttpError(response.statusCode, body, model);
    }

    var emittedAny = false;
    final lines = response.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    await for (final line in lines) {
      final trimmed = line.trim();
      if (!trimmed.startsWith('data:')) continue;
      final payload = trimmed.substring(5).trim();
      if (payload.isEmpty || payload == '[DONE]') continue;
      final text = extractTextFromChunk(payload);
      if (text.isNotEmpty) {
        emittedAny = true;
        yield text;
      }
    }
    if (!emittedAny) {
      throw const GeminiException(
        'Gemini không trả về nội dung nào (có thể bị bộ lọc an toàn chặn). Hãy thử điều chỉnh gợi ý.',
      );
    }
  }

  /// Tóm tắt ngắn gọn diễn biến chương mới để cộng dồn vào Hồ sơ truyện.
  Future<String> summarizeChapter({
    required String apiKey,
    required String model,
    required String chapterTitle,
    required String chapterContent,
  }) async {
    _requireKey(apiKey);
    final prompt = '''
Hãy tóm tắt thật ngắn gọn (3–5 câu, dạng gạch đầu dòng) các tình tiết quan trọng, nhân vật mới xuất hiện, vật phẩm/cảnh giới hoặc manh mối mới trong chương truyện sau để dùng làm trí nhớ viết các chương tiếp theo. Chỉ xuất các gạch đầu dòng, không thêm lời mở đầu:

$chapterTitle

$chapterContent
''';
    return _generateText(
      apiKey: apiKey,
      model: model,
      prompt: prompt,
      temperature: 0.3,
      maxOutputTokens: 512,
    );
  }

  /// Tách tiêu đề chương và nội dung Markdown chuẩn từ văn bản AI sinh ra.
  static ({String title, String content}) extractChapterTitleAndContent(
    String rawText,
    int chapterNumber,
  ) {
    final normalized = rawText.replaceAll('\r\n', '\n').trim();
    final lines = normalized.split('\n');
    final firstLine = lines.isEmpty ? '' : lines.first.trim();
    if (firstLine.startsWith('#')) {
      final title = firstLine.replaceFirst(RegExp(r'^#+\s*'), '').trim();
      final body = lines.skip(1).join('\n').trim();
      final cleanTitle = title.isEmpty ? 'Chương $chapterNumber' : title;
      return (title: cleanTitle, content: '# $cleanTitle\n\n$body');
    }
    final fallbackTitle = 'Chương $chapterNumber';
    return (title: fallbackTitle, content: '# $fallbackTitle\n\n$normalized');
  }

  /// Rút văn bản từ một chunk JSON của Gemini REST API.
  static String extractTextFromChunk(String jsonPayload) {
    try {
      final map = jsonDecode(jsonPayload);
      if (map is! Map<String, Object?>) return '';
      final candidates = map['candidates'];
      if (candidates is! List || candidates.isEmpty) return '';
      final first = candidates.first;
      if (first is! Map<String, Object?>) return '';
      final content = first['content'];
      if (content is! Map<String, Object?>) return '';
      final parts = content['parts'];
      if (parts is! List) return '';
      final buf = StringBuffer();
      for (final p in parts) {
        if (p is Map<String, Object?> && p['text'] is String) {
          buf.write(p['text']! as String);
        }
      }
      return buf.toString();
    } catch (_) {
      return '';
    }
  }

  Future<String> _generateText({
    required String apiKey,
    required String model,
    required String prompt,
    double temperature = 0.7,
    int maxOutputTokens = 2048,
  }) async {
    final m = model.trim().isEmpty ? defaultModel : model.trim();
    final uri = Uri.https(
      'generativelanguage.googleapis.com',
      '/v1beta/models/$m:generateContent',
    );
    final http.Response res;
    try {
      res = await _client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': apiKey.trim(),
            },
            body: jsonEncode({
              'contents': [
                {
                  'role': 'user',
                  'parts': [
                    {'text': prompt},
                  ],
                },
              ],
              'generationConfig': {
                'temperature': temperature,
                'maxOutputTokens': maxOutputTokens,
              },
            }),
          )
          .timeout(timeout);
    } on SocketException {
      throw const GeminiException(
        'Không có kết nối mạng tới Gemini. Kiểm tra internet rồi thử lại.',
      );
    } on TimeoutException {
      throw const GeminiException(
        'Gemini phản hồi quá lâu (hết thời gian chờ). Hãy thử lại.',
      );
    } on http.ClientException catch (e) {
      throw GeminiException('Lỗi kết nối Gemini: ${e.message}');
    }

    final bodyText = utf8.decode(res.bodyBytes, allowMalformed: true);
    if (res.statusCode != 200) {
      throw _mapHttpError(res.statusCode, bodyText, m);
    }
    final text = extractTextFromChunk(bodyText).trim();
    if (text.isEmpty) {
      throw const GeminiException(
        'Gemini trả về kết quả rỗng. Hãy thử lại sau.',
      );
    }
    return text;
  }

  static void _requireKey(String apiKey) {
    if (apiKey.trim().isEmpty) {
      throw const GeminiException(
        'Chưa nhập Gemini API Key. Hãy mở "Cài đặt AI (Gemini)" để nhập khóa.',
      );
    }
  }

  static GeminiException _mapHttpError(int code, String body, String model) {
    String detail = '';
    try {
      final m = jsonDecode(body);
      if (m is Map<String, Object?>) {
        final err = m['error'];
        if (err is Map<String, Object?> && err['message'] is String) {
          detail = err['message']! as String;
        }
      }
    } catch (_) {}

    if (code == 400 || code == 401 || code == 403) {
      return GeminiException(
        'API Key không hợp lệ hoặc bị từ chối ($code).'
        '${detail.isNotEmpty ? ' ($detail)' : ''}',
      );
    }
    if (code == 404) {
      return GeminiException(
        'Không tìm thấy model "$model" (404). Hãy chọn model khác trong Cài đặt AI.',
      );
    }
    if (code == 429) {
      return const GeminiException(
        'Đã vượt giới hạn gọi Gemini API (429). Vui lòng đợi một lát rồi thử lại.',
      );
    }
    return GeminiException(
      'Lỗi Gemini API (mã $code).${detail.isNotEmpty ? ' $detail' : ''}',
    );
  }

  void close() => _client.close();
}
