import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';

import '../../models/app_settings.dart';
import '../../models/live_turn.dart';
import '../config/app_config.dart';
import '../utils/formatters.dart';
import '../utils/json_utils.dart';
import 'gemini_error.dart';

/// Kết quả dịch nhanh một lượt nói trong Nghe dịch trực tiếp.
class LiveTranslateOutput {
  const LiveTranslateOutput({
    required this.detectedLang,
    required this.targetLang,
    required this.originalText,
    this.reading,
    required this.translatedText,
  });

  final String detectedLang;
  final String targetLang;
  final String originalText;
  final String? reading;
  final String translatedText;

  factory LiveTranslateOutput.fromRawJson(
    String rawText, {
    String fallbackTargetLang = 'vi',
  }) {
    final map = JsonUtils.decodeJsonObject(rawText);
    return LiveTranslateOutput(
      detectedLang: AppFormatters.normalizeLangCode(
        (map['detectedLang'] ?? map['detected_lang'])?.toString(),
      ),
      targetLang: AppFormatters.normalizeLangCode(
        (map['targetLang'] ?? map['target_lang'] ?? fallbackTargetLang)
            .toString(),
      ),
      originalText:
          (map['originalText'] ?? map['original_text'] ?? '').toString().trim(),
      reading: JsonUtils.nullableString(map['reading']),
      translatedText:
          (map['translatedText'] ?? map['translated_text'] ?? '')
              .toString()
              .trim(),
    );
  }
}

/// Dịch vụ Nghe dịch trực tiếp (audio base64 inline hoặc text) dùng Gemini 2.5 Flash.
class GeminiLiveTranslateService {
  GeminiLiveTranslateService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: AppConfig.geminiBaseUrl,
                connectTimeout: AppConfig.connectionTestTimeout,
                receiveTimeout: AppConfig.liveTranslateTimeout,
                sendTimeout: AppConfig.liveTranslateTimeout,
              ),
            );

  final Dio _dio;

  /// Dịch đoạn audio ngắn (2–12s) kèm 3 câu ngữ cảnh gần nhất.
  Future<LiveTranslateOutput?> translateAudioClip({
    required String apiKey,
    required File audioFile,
    required LanguagePair languagePair,
    String? forcedSourceLang,
    String? forcedTargetLang,
    required JapanesePoliteness japanesePoliteness,
    required bool includeReading,
    List<LiveTurn> recentTurns = const [],
    List<String> glossary = const [],
    bool subtitleMode = false,
  }) async {
    if (apiKey.trim().isEmpty) {
      throw const GeminiApiException(
        'Vui lòng nhập Gemini API Key trong phần Cài đặt.',
      );
    }
    if (!await audioFile.exists()) {
      return null;
    }
    final bytes = await audioFile.readAsBytes();
    if (bytes.length < 600) {
      // Quá nhỏ, khả năng chỉ là nhiễu hoặc im lặng.
      return null;
    }

    final base64Audio = base64Encode(bytes);
    final mimeType = AppConfig.mimeTypeForPath(audioFile.path);
    final prompt = _buildPrompt(
      languagePair: languagePair,
      forcedSourceLang: forcedSourceLang,
      forcedTargetLang: forcedTargetLang,
      japanesePoliteness: japanesePoliteness,
      includeReading: includeReading,
      recentTurns: recentTurns,
      glossary: glossary,
      subtitleMode: subtitleMode,
      inputText: null,
    );

    return _sendRequest(
      apiKey: apiKey,
      parts: [
        {
          'inline_data': {'mime_type': mimeType, 'data': base64Audio},
        },
        {'text': prompt},
      ],
      fallbackTargetLang: forcedTargetLang ?? 'vi',
    );
  }

  /// Dịch nhanh từ văn bản (dùng khi người dùng nhập tay hoặc test).
  Future<LiveTranslateOutput?> translateText({
    required String apiKey,
    required String text,
    required LanguagePair languagePair,
    String? forcedSourceLang,
    String? forcedTargetLang,
    required JapanesePoliteness japanesePoliteness,
    required bool includeReading,
    List<LiveTurn> recentTurns = const [],
    List<String> glossary = const [],
    bool subtitleMode = false,
  }) async {
    if (apiKey.trim().isEmpty) {
      throw const GeminiApiException(
        'Vui lòng nhập Gemini API Key trong phần Cài đặt.',
      );
    }
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;

    final prompt = _buildPrompt(
      languagePair: languagePair,
      forcedSourceLang: forcedSourceLang,
      forcedTargetLang: forcedTargetLang,
      japanesePoliteness: japanesePoliteness,
      includeReading: includeReading,
      recentTurns: recentTurns,
      glossary: glossary,
      subtitleMode: subtitleMode,
      inputText: trimmed,
    );

    return _sendRequest(
      apiKey: apiKey,
      parts: [
        {'text': prompt},
      ],
      fallbackTargetLang: forcedTargetLang ?? 'vi',
    );
  }

  Future<LiveTranslateOutput?> _sendRequest({
    required String apiKey,
    required List<Map<String, dynamic>> parts,
    required String fallbackTargetLang,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/v1beta/models/${AppConfig.geminiModel}:generateContent',
        queryParameters: {'key': apiKey.trim()},
        options: Options(
          receiveTimeout: AppConfig.liveTranslateTimeout,
          sendTimeout: AppConfig.liveTranslateTimeout,
        ),
        data: {
          'contents': [
            {'role': 'user', 'parts': parts},
          ],
          'generationConfig': {
            'temperature': 0.1,
            'responseMimeType': 'application/json',
            'responseSchema': {
              'type': 'OBJECT',
              'properties': {
                'detectedLang': {'type': 'STRING'},
                'targetLang': {'type': 'STRING'},
                'originalText': {'type': 'STRING'},
                'reading': {'type': 'STRING', 'nullable': true},
                'translatedText': {'type': 'STRING'},
              },
              'required': [
                'detectedLang',
                'targetLang',
                'originalText',
                'translatedText',
              ],
            },
          },
        },
      );

      final candidates = response.data?['candidates'];
      if (candidates is! List || candidates.isEmpty) return null;
      final content = candidates.first['content'];
      if (content is! Map || content['parts'] is! List) return null;

      final textBuf = StringBuffer();
      for (final part in content['parts'] as List) {
        if (part is Map && part['text'] != null) {
          textBuf.write(part['text'].toString());
        }
      }
      final raw = textBuf.toString().trim();
      if (raw.isEmpty) return null;

      final parsed = LiveTranslateOutput.fromRawJson(
        raw,
        fallbackTargetLang: fallbackTargetLang,
      );
      if (parsed.originalText.isEmpty && parsed.translatedText.isEmpty) {
        return null;
      }
      return parsed;
    } on DioException catch (e) {
      throw GeminiApiException.fromDio(e);
    } on FormatException {
      return null;
    }
  }

  String _buildPrompt({
    required LanguagePair languagePair,
    String? forcedSourceLang,
    String? forcedTargetLang,
    required JapanesePoliteness japanesePoliteness,
    required bool includeReading,
    required List<LiveTurn> recentTurns,
    required List<String> glossary,
    required bool subtitleMode,
    required String? inputText,
  }) {
    final contextTurns = recentTurns.length > 3
        ? recentTurns.sublist(recentTurns.length - 3)
        : recentTurns;

    final contextSection = contextTurns.isEmpty
        ? 'Chưa có ngữ cảnh trước đó.'
        : contextTurns
            .map(
              (t) =>
                  '- (${t.detectedLang}->${t.targetLang}) "${t.originalText}" => "${t.translatedText}"',
            )
            .join('\n');

    final glossarySection = glossary.isEmpty
        ? ''
        : '\nThuật ngữ / tên riêng ưu tiên: ${glossary.join(', ')}.';

    final styleRule = japanesePoliteness == JapanesePoliteness.keigo
        ? 'Khi dịch sang tiếng Nhật (`ja`), BẮT BUỘC dùng văn phong công sở lịch sự (Desu/Masu hoặc Keigo chuẩn).'
        : 'Khi dịch sang tiếng Nhật (`ja`), dùng văn phong thân mật tự nhiên (Casual / Tameguchi).';

    final pairRule = subtitleMode
        ? 'Đây là chế độ PHỤ ĐỀ TRỰC TIẾP (Live Subtitle). Nhận diện câu nói (`vi`, `ja`, hoặc `en`) và luôn dịch sang Tiếng Việt (`vi`) (nếu người nói đã dùng tiếng Việt thì giữ/chuẩn hóa câu tiếng Việt tự nhiên).'
        : (forcedSourceLang != null && forcedTargetLang != null)
            ? 'Người nói đang nói ngôn ngữ nguồn `${AppFormatters.languageLabelVi(forcedSourceLang)}` (`$forcedSourceLang`) và cần dịch sang `${AppFormatters.languageLabelVi(forcedTargetLang)}` (`$forcedTargetLang`).'
            : _pairInstruction(languagePair);

    final readingRule = includeReading
        ? 'Nếu câu gốc hoặc bản dịch là tiếng Nhật (`ja`), hãy điền `reading` bằng phiên âm Hiragana (Furigana) hoặc Romaji dễ đọc cho phần tiếng Nhật; nếu không liên quan tiếng Nhật thì để chuỗi rỗng `""`.'
        : 'Trường `reading` để `""`.';

    final inputRule = inputText != null
        ? '\nVăn bản cần dịch: "$inputText"'
        : '\nNếu đoạn audio chỉ có tiếng ồn hoặc im lặng không có lời nói rõ ràng, hãy trả `originalText: ""` và `translatedText: ""`.';

    return '''
Bạn là phiên dịch viên trực tiếp Việt - Nhật - Anh siêu nhanh và chính xác.
$pairRule
$styleRule
$readingRule$glossarySection

Ngữ cảnh 3 câu gần nhất (để giữ mạch xưng hô & thuật ngữ đồng nhất):
$contextSection
$inputRule

Trả về đúng JSON gồm: `detectedLang` (`vi`|`ja`|`en`), `targetLang` (`vi`|`ja`|`en`), `originalText`, `reading`, `translatedText`.
''';
  }

  String _pairInstruction(LanguagePair pair) {
    switch (pair) {
      case LanguagePair.viJa:
        return 'Cặp ngôn ngữ là Việt ↔ Nhật (`vi` <-> `ja`): nói tiếng Việt thì dịch sang tiếng Nhật, nói tiếng Nhật thì dịch sang tiếng Việt.';
      case LanguagePair.viEn:
        return 'Cặp ngôn ngữ là Việt ↔ Anh (`vi` <-> `en`): nói tiếng Việt thì dịch sang tiếng Anh, nói tiếng Anh thì dịch sang tiếng Việt.';
      case LanguagePair.jaEn:
        return 'Cặp ngôn ngữ là Nhật ↔ Anh (`ja` <-> `en`): nói tiếng Nhật thì dịch sang tiếng Anh, nói tiếng Anh thì dịch sang tiếng Nhật.';
      case LanguagePair.auto:
        return 'Tự động nhận diện trong 3 ngôn ngữ (`vi`, `ja`, `en`): nếu nói `ja` hoặc `en` thì dịch sang `vi`; nếu nói `vi` thì dịch sang `ja` (hoặc `en` theo ngữ cảnh hội thoại gần nhất).';
    }
  }
}
