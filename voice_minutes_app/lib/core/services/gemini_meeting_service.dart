import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../models/live_turn.dart';
import '../../models/meeting.dart';
import '../../models/meeting_analysis_result.dart';
import '../../models/meeting_bookmark.dart';
import '../../models/meeting_chat_message.dart';
import '../../models/transcript_segment.dart';
import '../config/app_config.dart';
import '../utils/formatters.dart';
import '../utils/json_utils.dart';
import 'gemini_error.dart';

/// Giao tiếp với Gemini 2.5 Flash REST & File API để phân tích cuộc họp đa ngôn ngữ.
class GeminiMeetingService {
  GeminiMeetingService({
    Dio? dio,
    this.longMeetingThresholdMs = AppConfig.longMeetingThresholdMs,
    this.chunkBlockDurationMs = AppConfig.chunkBlockDurationMs,
  }) : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: AppConfig.geminiBaseUrl,
                connectTimeout: AppConfig.connectionTestTimeout,
                receiveTimeout: AppConfig.analyzeTimeout,
                sendTimeout: AppConfig.uploadTimeout,
              ),
            );

  final Dio _dio;
  final int longMeetingThresholdMs;
  final int chunkBlockDurationMs;
  static const _uuid = Uuid();

  void _requireApiKey(String apiKey) {
    if (apiKey.trim().isEmpty) {
      throw const GeminiApiException(
        'Vui lòng nhập Gemini API Key trong phần Cài đặt trước khi phân tích.',
      );
    }
  }

  /// Kiểm tra kết nối và tính hợp lệ của API Key với Gemini 2.5 Flash.
  Future<bool> testConnection(String apiKey) async {
    _requireApiKey(apiKey);
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/v1beta/models/${AppConfig.geminiModel}',
        queryParameters: {'key': apiKey.trim()},
        options: Options(
          receiveTimeout: AppConfig.connectionTestTimeout,
          sendTimeout: AppConfig.connectionTestTimeout,
        ),
      );
      return response.statusCode == 200 && response.data != null;
    } on DioException catch (e) {
      throw GeminiApiException.fromDio(e);
    }
  }

  /// Upload file audio qua Gemini File API Resumable Upload và đợi trạng thái ACTIVE.
  Future<({String fileUri, String mimeType})> uploadAudioFile({
    required String apiKey,
    required File audioFile,
    void Function(double progress)? onProgress,
  }) async {
    _requireApiKey(apiKey);
    if (!await audioFile.exists()) {
      throw const GeminiApiException('Không tìm thấy file ghi âm trên thiết bị.');
    }

    final fileLength = await audioFile.length();
    if (fileLength <= 0) {
      throw const GeminiApiException('File ghi âm bị rỗng hoặc chưa hoàn tất.');
    }

    final mimeType = AppConfig.mimeTypeForPath(audioFile.path);
    final fileName = p.basename(audioFile.path);

    try {
      // Bước 1: Khởi tạo phiên resumable upload.
      final startRes = await _dio.post<dynamic>(
        '/upload/v1beta/files',
        queryParameters: {'key': apiKey.trim()},
        data: jsonEncode({
          'file': {'display_name': fileName},
        }),
        options: Options(
          headers: {
            'X-Goog-Upload-Protocol': 'resumable',
            'X-Goog-Upload-Command': 'start',
            'X-Goog-Upload-Header-Content-Length': fileLength.toString(),
            'X-Goog-Upload-Header-Content-Type': mimeType,
            'Content-Type': 'application/json',
          },
          receiveTimeout: AppConfig.uploadTimeout,
        ),
      );

      final uploadUrl = startRes.headers.value('x-goog-upload-url');
      if (uploadUrl == null || uploadUrl.trim().isEmpty) {
        throw const GeminiApiException(
          'Không nhận được URL upload từ Gemini File API.',
        );
      }

      // Bước 2: Upload nội dung file theo stream kèm theo dõi tiến trình.
      final uploadRes = await _dio.post<Map<String, dynamic>>(
        uploadUrl,
        data: audioFile.openRead(),
        options: Options(
          headers: {
            'Content-Length': fileLength.toString(),
            'X-Goog-Upload-Offset': '0',
            'X-Goog-Upload-Command': 'upload, finalize',
            'Content-Type': mimeType,
          },
          sendTimeout: AppConfig.uploadTimeout,
          receiveTimeout: AppConfig.uploadTimeout,
        ),
        onSendProgress: (sent, total) {
          final effectiveTotal = total > 0 ? total : fileLength;
          onProgress?.call((sent / effectiveTotal).clamp(0.0, 1.0));
        },
      );

      final fileMap = uploadRes.data?['file'];
      if (fileMap is! Map) {
        throw const GeminiApiException(
          'Gemini File API không trả về thông tin file hợp lệ.',
        );
      }

      final fileUri = fileMap['uri']?.toString() ?? '';
      final resourceName = fileMap['name']?.toString() ?? '';
      var state = fileMap['state']?.toString() ?? 'ACTIVE';

      if (fileUri.isEmpty) {
        throw const GeminiApiException('Thiếu file URI từ Gemini File API.');
      }

      // Bước 3: Chờ Gemini xử lý audio tới trạng thái ACTIVE.
      var attempts = 0;
      while (state == 'PROCESSING' && resourceName.isNotEmpty && attempts < 30) {
        await Future<void>.delayed(const Duration(seconds: 2));
        final pollRes = await _dio.get<Map<String, dynamic>>(
          '/v1beta/$resourceName',
          queryParameters: {'key': apiKey.trim()},
        );
        state = pollRes.data?['state']?.toString() ?? 'ACTIVE';
        if (state == 'FAILED') {
          throw const GeminiApiException(
            'Gemini không thể xử lý định dạng file âm thanh này.',
          );
        }
        attempts++;
      }

      if (state != 'ACTIVE') {
        throw const GeminiApiException(
          'Gemini đang xử lý file âm thanh quá lâu. Vui lòng thử phân tích lại sau ít phút.',
        );
      }

      return (fileUri: fileUri, mimeType: mimeType);
    } on DioException catch (e) {
      throw GeminiApiException.fromDio(e);
    }
  }

  /// Phân tích file ghi âm cuộc họp đa ngôn ngữ (Việt–Nhật–Anh) ra JSON có cấu trúc.
  Future<MeetingAnalysisResult> analyzeMeetingAudio({
    required String apiKey,
    required Meeting meeting,
    List<MeetingBookmark> bookmarks = const [],
    List<String> glossary = const [],
    void Function(String stage, double progress)? onStageProgress,
  }) async {
    _requireApiKey(apiKey);
    final audioPath = meeting.audioPath;
    if (audioPath == null || audioPath.trim().isEmpty) {
      throw const GeminiApiException('Cuộc họp chưa có file ghi âm.');
    }

    onStageProgress?.call('Đang tải file ghi âm lên Gemini...', 0.05);
    final uploaded = await uploadAudioFile(
      apiKey: apiKey,
      audioFile: File(audioPath),
      onProgress: (p) {
        onStageProgress?.call('Đang tải file ghi âm lên Gemini...', p);
      },
    );

    if (meeting.durationMs > longMeetingThresholdMs) {
      onStageProgress?.call(
        'Cuộc họp dài — chuẩn bị phân tích theo từng block...',
        1.0,
      );
      return _analyzeLongMeetingInBlocks(
        apiKey: apiKey,
        meeting: meeting,
        fileUri: uploaded.fileUri,
        mimeType: uploaded.mimeType,
        bookmarks: bookmarks,
        glossary: glossary,
        onStageProgress: onStageProgress,
      );
    }

    onStageProgress?.call(
      'AI đang bóc băng đa ngôn ngữ & tóm tắt tiếng Việt...',
      1.0,
    );

    final prompt = _buildMeetingAudioPrompt(
      bookmarks: bookmarks,
      glossary: glossary,
    );

    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/v1beta/models/${AppConfig.geminiModel}:generateContent',
        queryParameters: {'key': apiKey.trim()},
        options: Options(
          receiveTimeout: AppConfig.analyzeTimeout,
          sendTimeout: AppConfig.connectionTestTimeout,
        ),
        data: {
          'contents': [
            {
              'role': 'user',
              'parts': [
                {
                  'file_data': {
                    'mime_type': uploaded.mimeType,
                    'file_uri': uploaded.fileUri,
                  },
                },
                {'text': prompt},
              ],
            },
          ],
          'generationConfig': {
            'temperature': 0.2,
            'responseMimeType': 'application/json',
            'responseSchema': _meetingAnalysisResponseSchema(
              includeSegments: true,
            ),
          },
        },
      );

      final rawJsonText = _extractResponseText(response.data);
      return MeetingAnalysisResult.parseGeminiJson(
        rawJsonText,
        meetingId: meeting.id,
        fallbackTitle: meeting.title,
      );
    } on DioException catch (e) {
      throw GeminiApiException.fromDio(e);
    } on FormatException {
      throw const GeminiApiException(
        'AI trả về JSON chưa đúng định dạng. Vui lòng bấm Phân tích lại.',
      );
    }
  }

  /// Chia nhỏ cuộc họp siêu dài thành các block thời gian đều nhau, bóc băng từng phần rồi hợp nhất.
  Future<MeetingAnalysisResult> _analyzeLongMeetingInBlocks({
    required String apiKey,
    required Meeting meeting,
    required String fileUri,
    required String mimeType,
    required List<MeetingBookmark> bookmarks,
    required List<String> glossary,
    void Function(String stage, double progress)? onStageProgress,
  }) async {
    final safeBlockMs = chunkBlockDurationMs > 0
        ? chunkBlockDurationMs
        : AppConfig.chunkBlockDurationMs;
    final blocks = <({int startMs, int endMs})>[];
    for (var start = 0; start < meeting.durationMs; start += safeBlockMs) {
      final end = (start + safeBlockMs) < meeting.durationMs
          ? (start + safeBlockMs)
          : meeting.durationMs;
      blocks.add((startMs: start, endMs: end));
    }

    final collectedSegments = <TranscriptSegment>[];
    final knownSpeakers = <String>{};

    for (var i = 0; i < blocks.length; i++) {
      final block = blocks[i];
      final startLabel = AppFormatters.formatDurationMs(block.startMs);
      final endLabel = AppFormatters.formatDurationMs(block.endMs);
      final pct = 0.15 + 0.70 * ((i + 1) / blocks.length);

      onStageProgress?.call(
        'Đang bóc băng phần ${i + 1}/${blocks.length} ($startLabel – $endLabel)...',
        pct,
      );

      final blockBookmarks = bookmarks
          .where(
            (b) =>
                b.timestampMs >= block.startMs && b.timestampMs <= block.endMs,
          )
          .toList();

      final blockPrompt = _buildBlockTranscriptPrompt(
        startMs: block.startMs,
        endMs: block.endMs,
        knownSpeakers: knownSpeakers.toList(),
        bookmarks: blockBookmarks,
        glossary: glossary,
      );

      try {
        final response = await _dio.post<Map<String, dynamic>>(
          '/v1beta/models/${AppConfig.geminiModel}:generateContent',
          queryParameters: {'key': apiKey.trim()},
          options: Options(
            receiveTimeout: AppConfig.analyzeTimeout,
            sendTimeout: AppConfig.connectionTestTimeout,
          ),
          data: {
            'contents': [
              {
                'role': 'user',
                'parts': [
                  {
                    'file_data': {
                      'mime_type': mimeType,
                      'file_uri': fileUri,
                    },
                  },
                  {'text': blockPrompt},
                ],
              },
            ],
            'generationConfig': {
              'temperature': 0.2,
              'responseMimeType': 'application/json',
              'responseSchema': _segmentsOnlyResponseSchema(),
            },
          },
        );

        final rawJsonText = _extractResponseText(response.data);
        final blockSegs = parseBlockSegmentsJson(
          rawJsonText,
          meetingId: meeting.id,
        );
        for (final seg in blockSegs) {
          knownSpeakers.add(seg.speakerLabel);
          collectedSegments.add(seg);
        }
      } on DioException catch (e) {
        throw GeminiApiException.fromDio(e);
      } on FormatException {
        throw GeminiApiException(
          'Lỗi parse transcript phần ${i + 1}/${blocks.length}. Vui lòng bấm Phân tích lại.',
        );
      }
    }

    final mergedSegments = mergeAndNormalizeSegments(
      collectedSegments,
      meetingId: meeting.id,
    );

    onStageProgress?.call(
      'Đang tổng hợp biên bản tiếng Việt thống nhất...',
      0.92,
    );

    final summaryResult = await _summarizeMergedTranscript(
      apiKey: apiKey,
      meeting: meeting,
      segments: mergedSegments,
      bookmarks: bookmarks,
      glossary: glossary,
    );

    final combinedLangs = {
      ...summaryResult.detectedLanguages,
      ...mergedSegments.map((s) => s.languageCode),
    }.toList();

    return MeetingAnalysisResult(
      suggestedTitle: summaryResult.suggestedTitle,
      detectedLanguages: combinedLangs.isEmpty ? ['vi'] : combinedLangs,
      summary: summaryResult.summary,
      segments: mergedSegments,
      actionItems: summaryResult.actionItems,
    );
  }

  /// Parse danh sách `segments` từ JSON trả về cho một block thời gian.
  static List<TranscriptSegment> parseBlockSegmentsJson(
    String rawText, {
    required String meetingId,
  }) {
    final json = JsonUtils.decodeJsonObject(rawText);
    final rawList = json['segments'];
    if (rawList is! List) return const [];

    final parsed = <TranscriptSegment>[];
    for (var i = 0; i < rawList.length; i++) {
      final item = rawList[i];
      if (item is Map) {
        final seg = TranscriptSegment.fromJson(
          Map<String, dynamic>.from(item),
          fallbackId: _uuid.v4(),
          fallbackMeetingId: meetingId,
          fallbackSeq: i,
        );
        if (seg.originalText.isNotEmpty || seg.viText.isNotEmpty) {
          parsed.add(seg);
        }
      }
    }
    return parsed;
  }

  /// Sắp xếp, khử trùng lặp biên block và đánh số `seq` liên tục cho toàn bộ segments.
  static List<TranscriptSegment> mergeAndNormalizeSegments(
    List<TranscriptSegment> segments, {
    required String meetingId,
  }) {
    if (segments.isEmpty) return const [];
    final sorted = List<TranscriptSegment>.from(segments)
      ..sort((a, b) {
        final cmpStart = a.startMs.compareTo(b.startMs);
        if (cmpStart != 0) return cmpStart;
        return a.endMs.compareTo(b.endMs);
      });

    final merged = <TranscriptSegment>[];
    for (final seg in sorted) {
      if (merged.isNotEmpty) {
        final prev = merged.last;
        final prevNorm = _normalizeTextForDedup(prev.originalText);
        final curNorm = _normalizeTextForDedup(seg.originalText);
        final closeInTime = (seg.startMs - prev.startMs).abs() <= 5000;
        final isDuplicate = prevNorm.isNotEmpty &&
            prevNorm == curNorm &&
            (closeInTime || seg.startMs < prev.endMs);
        if (isDuplicate) {
          continue;
        }
      }

      merged.add(
        seg.copyWith(
          id: seg.id.isNotEmpty ? seg.id : _uuid.v4(),
          meetingId: meetingId,
          seq: merged.length,
        ),
      );
    }
    return merged;
  }

  static String _normalizeTextForDedup(String text) {
    return text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  Future<MeetingAnalysisResult> _summarizeMergedTranscript({
    required String apiKey,
    required Meeting meeting,
    required List<TranscriptSegment> segments,
    required List<MeetingBookmark> bookmarks,
    required List<String> glossary,
  }) async {
    final transcriptBuf = StringBuffer();
    for (final seg in segments) {
      final ts = AppFormatters.formatDurationMs(seg.startMs);
      transcriptBuf.writeln(
        '[$ts] ${seg.speakerLabel} (${seg.languageCode.toUpperCase()}): '
        '${seg.originalText} -> Tiếng Việt: ${seg.viText}',
      );
    }

    final bookmarkNote = bookmarks.isEmpty
        ? ''
        : '\nMốc đánh dấu quan trọng:\n${bookmarks.map((b) => '- [${AppFormatters.formatDurationMs(b.timestampMs)}] ${b.note}').join('\n')}\n';

    final glossaryNote = glossary.isEmpty
        ? ''
        : '\nTừ điển thuật ngữ / tên riêng: ${glossary.join(', ')}.\n';

    final prompt = '''
Bạn là thư ký cuộc họp song ngữ Việt - Nhật - Anh chuyên nghiệp.
Dưới đây là toàn bộ transcript đã bóc băng từ một cuộc họp dài (${AppFormatters.formatDurationMs(meeting.durationMs)}):
$glossaryNote$bookmarkNote
---
$transcriptBuf
---

Hãy tổng hợp thành MỘT biên bản cuộc họp thống nhất hoàn toàn bằng TIẾNG VIỆT tự nhiên, chuẩn công sở theo đúng schema JSON:
- suggestedTitle: Tiêu đề cuộc họp ngắn gọn, chuyên nghiệp bằng tiếng Việt.
- detectedLanguages: Mảng mã ngôn ngữ xuất hiện (`vi`, `ja`, `en`).
- summaryVi:
  - overview: Tóm tắt tổng quan 3–5 câu bằng tiếng Việt (nêu rõ sắc thái/ẩn ý nếu có kính ngữ Nhật).
  - keyPoints: Các nội dung thảo luận chính gom theo chủ đề xuyên suốt toàn cuộc họp.
  - decisions: Các quyết định đã chốt.
  - actionItems: Đầu việc cần làm (`assignee`, `task`, `dueDate`).
  - openQuestions: Vấn đề còn bỏ ngỏ / Cần làm rõ thêm.
''';

    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/v1beta/models/${AppConfig.geminiModel}:generateContent',
        queryParameters: {'key': apiKey.trim()},
        options: Options(
          receiveTimeout: AppConfig.analyzeTimeout,
          sendTimeout: AppConfig.connectionTestTimeout,
        ),
        data: {
          'contents': [
            {
              'role': 'user',
              'parts': [
                {'text': prompt},
              ],
            },
          ],
          'generationConfig': {
            'temperature': 0.2,
            'responseMimeType': 'application/json',
            'responseSchema': _meetingAnalysisResponseSchema(
              includeSegments: false,
            ),
          },
        },
      );

      final rawJsonText = _extractResponseText(response.data);
      return MeetingAnalysisResult.parseGeminiJson(
        rawJsonText,
        meetingId: meeting.id,
        fallbackTitle: meeting.title,
        preserveExistingSegments: true,
      );
    } on DioException catch (e) {
      throw GeminiApiException.fromDio(e);
    } on FormatException {
      throw const GeminiApiException(
        'AI trả về tóm tắt chưa đúng định dạng JSON. Vui lòng bấm Phân tích lại.',
      );
    }
  }

  String _buildBlockTranscriptPrompt({
    required int startMs,
    required int endMs,
    required List<String> knownSpeakers,
    required List<MeetingBookmark> bookmarks,
    required List<String> glossary,
  }) {
    final startSec = (startMs / 1000).floor();
    final endSec = (endMs / 1000).ceil();
    final startLabel = AppFormatters.formatDurationMs(startMs);
    final endLabel = AppFormatters.formatDurationMs(endMs);
    final speakersNote = knownSpeakers.isEmpty
        ? 'Dùng nhãn nhất quán ("Người nói 1", "Người nói 2"...).'
        : 'Giữ nhất quán tên người nói đã nhận diện trước đó: ${knownSpeakers.join(', ')}.';
    final glossaryNote = glossary.isEmpty ? 'Không có.' : glossary.join(', ');
    final bookmarkNote = bookmarks.isEmpty
        ? 'Không có.'
        : bookmarks
            .map(
              (b) =>
                  '- [${AppFormatters.formatDurationMs(b.timestampMs)}] ${b.note}',
            )
            .join('\n');

    return '''
Hãy nghe kỹ CHỈ ĐOẠN ÂM THANH từ mốc $startLabel ($startSec giây) đến $endLabel ($endSec giây) trong file ghi âm cuộc họp này.
Bỏ qua các đoạn ngoài khoảng [$startSec..$endSec] giây.

- $speakersNote
- Từ điển thuật ngữ / tên riêng cần giữ chính xác: $glossaryNote
- Mốc đánh dấu trong đoạn này:
$bookmarkNote

Trả về JSON gồm mảng `segments` cho các lượt phát biểu trong khoảng [$startSec..$endSec] giây:
- `speaker`: nhãn người nói.
- `startSeconds`, `endSeconds`: mốc giây thực tế tính từ đầu file audio (nằm trong [$startSec..$endSec]).
- `language`: `"vi"`, `"ja"`, hoặc `"en"`.
- `originalText`: chép nguyên văn câu nói.
- `reading`: nếu `language == "ja"` thì cung cấp Hiragana/Romaji; nếu không phải tiếng Nhật để `""`.
- `viText`: bản dịch tiếng Việt tự nhiên (nếu gốc tiếng Việt thì giữ nguyên/chuẩn hóa).
''';
  }

  Map<String, dynamic> _segmentsOnlyResponseSchema() {
    return {
      'type': 'OBJECT',
      'properties': {
        'segments': {
          'type': 'ARRAY',
          'items': {
            'type': 'OBJECT',
            'properties': {
              'speaker': {'type': 'STRING'},
              'startSeconds': {'type': 'NUMBER'},
              'endSeconds': {'type': 'NUMBER'},
              'language': {'type': 'STRING'},
              'originalText': {'type': 'STRING'},
              'reading': {'type': 'STRING', 'nullable': true},
              'viText': {'type': 'STRING'},
            },
            'required': [
              'speaker',
              'startSeconds',
              'endSeconds',
              'language',
              'originalText',
              'viText',
            ],
          },
        },
      },
      'required': ['segments'],
    };
  }

  /// Tóm tắt tiếng Việt từ phiên Nghe dịch trực tiếp (Live Subtitle).
  Future<MeetingAnalysisResult> summarizeLiveSession({
    required String apiKey,
    required String meetingId,
    required List<LiveTurn> turns,
    List<String> glossary = const [],
  }) async {
    _requireApiKey(apiKey);
    if (turns.isEmpty) {
      throw const GeminiApiException('Chưa có nội dung hội thoại để tóm tắt.');
    }

    final transcriptBuffer = StringBuffer();
    for (var i = 0; i < turns.length; i++) {
      final t = turns[i];
      final ts = AppFormatters.formatDurationMs(t.timestampMs ?? i * 3000);
      transcriptBuffer.writeln(
        '[$ts] (${t.detectedLang}): ${t.originalText} -> Tiếng Việt: ${t.translatedText}',
      );
    }

    final glossaryBlock = glossary.isEmpty
        ? ''
        : '\nTừ điển thuật ngữ / tên riêng ưu tiên: ${glossary.join(', ')}.\n';

    final prompt = '''
Bạn là thư ký cuộc họp song ngữ Việt - Nhật - Anh chuyên nghiệp.
Dưới đây là toàn bộ phụ đề hội thoại đã ghi nhận theo thời gian thực:
$glossaryBlock
---
$transcriptBuffer
---

Hãy tổng hợp thành biên bản cuộc họp chuẩn bằng TIẾNG VIỆT tự nhiên, rõ ràng theo đúng schema JSON:
- suggestedTitle: Tiêu đề cuộc họp ngắn gọn, súc tích bằng tiếng Việt.
- detectedLanguages: Danh sách mã ngôn ngữ xuất hiện (`vi`, `ja`, `en`).
- summaryVi:
  - overview: Tóm tắt tổng quan 3-5 câu bằng tiếng Việt (nêu rõ sắc thái/ẩn ý nếu có kính ngữ Nhật hoặc cách nói giảm nói tránh).
  - keyPoints: Các nội dung thảo luận chính gom theo chủ đề.
  - decisions: Các quyết định đã chốt.
  - actionItems: Đầu việc cần làm (`assignee`, `task`, `dueDate`).
  - openQuestions: Câu hỏi mở / vấn đề cần làm rõ thêm.
''';

    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/v1beta/models/${AppConfig.geminiModel}:generateContent',
        queryParameters: {'key': apiKey.trim()},
        options: Options(
          receiveTimeout: AppConfig.analyzeTimeout,
          sendTimeout: AppConfig.connectionTestTimeout,
        ),
        data: {
          'contents': [
            {
              'role': 'user',
              'parts': [
                {'text': prompt},
              ],
            },
          ],
          'generationConfig': {
            'temperature': 0.2,
            'responseMimeType': 'application/json',
            'responseSchema': _meetingAnalysisResponseSchema(
              includeSegments: false,
            ),
          },
        },
      );

      final rawJsonText = _extractResponseText(response.data);
      return MeetingAnalysisResult.parseGeminiJson(
        rawJsonText,
        meetingId: meetingId,
        fallbackTitle: 'Phiên nghe dịch trực tiếp',
        preserveExistingSegments: true,
      );
    } on DioException catch (e) {
      throw GeminiApiException.fromDio(e);
    } on FormatException {
      throw const GeminiApiException(
        'Không thể parse tóm tắt từ AI. Phiên dịch đã được lưu offline.',
      );
    }
  }

  /// Hỏi đáp trực tiếp với AI dựa trên tóm tắt và transcript cuộc họp.
  Future<String> askMeetingQuestion({
    required String apiKey,
    required Meeting meeting,
    required List<TranscriptSegment> segments,
    required List<MeetingChatMessage> history,
    required String question,
  }) async {
    _requireApiKey(apiKey);
    final trimmedQ = question.trim();
    if (trimmedQ.isEmpty) {
      throw const GeminiApiException('Vui lòng nhập câu hỏi.');
    }

    final contextBuf = StringBuffer()
      ..writeln('Tiêu đề cuộc họp: ${meeting.title}')
      ..writeln(
        'Thời gian: ${AppFormatters.formatDateTime(meeting.createdAt)}',
      );

    if (meeting.summary != null && !meeting.summary!.isEmpty) {
      contextBuf.writeln('Tóm tắt tiếng Việt: ${meeting.summary!.overview}');
      if (meeting.summary!.decisions.isNotEmpty) {
        contextBuf.writeln(
          'Quyết định: ${meeting.summary!.decisions.join('; ')}',
        );
      }
    }

    if (segments.isNotEmpty) {
      contextBuf.writeln('\n--- TRANSCRIPT CUỘC HỌP ---');
      for (final seg in segments) {
        final ts = AppFormatters.formatDurationMs(seg.startMs);
        contextBuf.writeln(
          '[$ts] ${seg.speakerLabel} (${seg.languageCode.toUpperCase()}): '
          '${seg.originalText} | Dịch VI: ${seg.viText}',
        );
      }
    }

    final contents = <Map<String, dynamic>>[
      {
        'role': 'user',
        'parts': [
          {
            'text':
                'Bạn là trợ lý cuộc họp thông minh. Hãy trả lời chính xác bằng tiếng Việt dựa trên dữ liệu cuộc họp dưới đây. Nếu có thông tin, hãy trích dẫn mốc thời gian [MM:SS] và tên người nói. Nếu cuộc họp không nhắc tới, hãy nói rõ là không có trong nội dung ghi âm.\n\n$contextBuf',
          },
        ],
      },
      {
        'role': 'model',
        'parts': [
          {
            'text':
                'Tôi đã nắm toàn bộ nội dung cuộc họp. Bạn cần hỏi thông tin gì?',
          },
        ],
      },
    ];

    final recentHistory = history.length > 10
        ? history.sublist(history.length - 10)
        : history;
    for (final msg in recentHistory) {
      contents.add({
        'role': msg.isUser ? 'user' : 'model',
        'parts': [
          {'text': msg.content},
        ],
      });
    }

    contents.add({
      'role': 'user',
      'parts': [
        {'text': trimmedQ},
      ],
    });

    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/v1beta/models/${AppConfig.geminiModel}:generateContent',
        queryParameters: {'key': apiKey.trim()},
        options: Options(
          receiveTimeout: const Duration(seconds: 60),
          sendTimeout: AppConfig.connectionTestTimeout,
        ),
        data: {
          'contents': contents,
          'generationConfig': {'temperature': 0.3},
        },
      );

      final answer = _extractResponseText(response.data).trim();
      if (answer.isEmpty) {
        throw const GeminiApiException('AI không trả về câu trả lời.');
      }
      return answer;
    } on DioException catch (e) {
      throw GeminiApiException.fromDio(e);
    }
  }

  String _buildMeetingAudioPrompt({
    required List<MeetingBookmark> bookmarks,
    required List<String> glossary,
  }) {
    final bookmarkNote = bookmarks.isEmpty
        ? 'Không có.'
        : bookmarks
            .map(
              (b) =>
                  '- [${AppFormatters.formatDurationMs(b.timestampMs)}] ${b.note.isEmpty ? "Mốc quan trọng" : b.note}',
            )
            .join('\n');

    final glossaryNote = glossary.isEmpty
        ? 'Không có.'
        : glossary.join(', ');

    return '''
Hãy nghe kỹ toàn bộ file âm thanh cuộc họp đa ngôn ngữ này. Cuộc họp có thể pha trộn Tiếng Việt (`vi`), Tiếng Nhật (`ja`, bao gồm kính ngữ và từ mượn Katakana IT), và Tiếng Anh (`en`).

Thông tin hỗ trợ từ người dùng:
1. Từ điển thuật ngữ / tên riêng cần nhận diện chính xác: $glossaryNote
2. Các mốc đánh dấu quan trọng (Bookmarks) do người dùng bấm khi ghi âm:
$bookmarkNote

Yêu cầu đầu ra JSON:
1. `suggestedTitle`: Đặt tiêu đề cuộc họp ngắn gọn, chuyên nghiệp bằng tiếng Việt.
2. `detectedLanguages`: Mảng các mã ngôn ngữ thực sự xuất hiện trong audio (`"vi"`, `"ja"`, `"en"`).
3. `summaryVi`: Toàn bộ viết bằng TIẾNG VIỆT tự nhiên, chuẩn công sở (giải thích rõ ẩn ý/sắc thái nếu có cách nói giảm nói tránh hoặc kính ngữ Nhật):
   - `overview`: Tóm tắt bối cảnh chính trong 3–5 câu.
   - `keyPoints`: Các chủ đề và ý chính đã thảo luận.
   - `decisions`: Các quyết định đã được chốt.
   - `actionItems`: Danh sách đầu việc (`assignee`, `task`, `dueDate` nếu có).
   - `openQuestions`: Vấn đề còn bỏ ngỏ hoặc cần xác nhận thêm.
4. `segments`: Phân tách từng lượt nói theo mốc thời gian và người nói (`"Người nói 1"`, `"Người nói 2"`...):
   - `speaker`: Nhãn người nói nhất quán xuyên suốt audio.
   - `startSeconds`, `endSeconds`: Mốc giây bắt đầu và kết thúc chính xác.
   - `language`: `"vi"`, `"ja"`, hoặc `"en"`.
   - `originalText`: Chép nguyên văn chính xác ngôn ngữ được nói.
   - `reading`: Nếu `language == "ja"`, cung cấp phiên âm Hiragana hoặc Romaji dễ đọc; nếu không phải tiếng Nhật để `""`.
   - `viText`: Dịch sát nghĩa, tự nhiên sang tiếng Việt (nếu gốc là tiếng Việt thì giữ nguyên hoặc chuẩn hóa câu).
''';
  }

  Map<String, dynamic> _meetingAnalysisResponseSchema({
    required bool includeSegments,
  }) {
    final properties = <String, dynamic>{
      'suggestedTitle': {'type': 'STRING'},
      'detectedLanguages': {
        'type': 'ARRAY',
        'items': {'type': 'STRING'},
      },
      'summaryVi': {
        'type': 'OBJECT',
        'properties': {
          'overview': {'type': 'STRING'},
          'keyPoints': {
            'type': 'ARRAY',
            'items': {'type': 'STRING'},
          },
          'decisions': {
            'type': 'ARRAY',
            'items': {'type': 'STRING'},
          },
          'actionItems': {
            'type': 'ARRAY',
            'items': {
              'type': 'OBJECT',
              'properties': {
                'assignee': {'type': 'STRING'},
                'task': {'type': 'STRING'},
                'dueDate': {'type': 'STRING', 'nullable': true},
              },
              'required': ['assignee', 'task'],
            },
          },
          'openQuestions': {
            'type': 'ARRAY',
            'items': {'type': 'STRING'},
          },
        },
        'required': [
          'overview',
          'keyPoints',
          'decisions',
          'actionItems',
          'openQuestions',
        ],
      },
    };

    final required = <String>[
      'suggestedTitle',
      'detectedLanguages',
      'summaryVi',
    ];

    if (includeSegments) {
      properties['segments'] = {
        'type': 'ARRAY',
        'items': {
          'type': 'OBJECT',
          'properties': {
            'speaker': {'type': 'STRING'},
            'startSeconds': {'type': 'NUMBER'},
            'endSeconds': {'type': 'NUMBER'},
            'language': {'type': 'STRING'},
            'originalText': {'type': 'STRING'},
            'reading': {'type': 'STRING', 'nullable': true},
            'viText': {'type': 'STRING'},
          },
          'required': [
            'speaker',
            'startSeconds',
            'endSeconds',
            'language',
            'originalText',
            'viText',
          ],
        },
      };
      required.add('segments');
    }

    return {
      'type': 'OBJECT',
      'properties': properties,
      'required': required,
    };
  }

  String _extractResponseText(Map<String, dynamic>? data) {
    if (data == null) {
      throw const GeminiApiException('Không nhận được phản hồi từ Gemini AI.');
    }
    final candidates = data['candidates'];
    if (candidates is! List || candidates.isEmpty) {
      throw const GeminiApiException('Gemini AI không trả về kết quả nào.');
    }
    final first = candidates.first;
    if (first is! Map) {
      throw const GeminiApiException('Cấu trúc phản hồi Gemini không hợp lệ.');
    }
    final content = first['content'];
    if (content is! Map || content['parts'] is! List) {
      throw const GeminiApiException('Phản hồi Gemini không chứa nội dung.');
    }
    final parts = content['parts'] as List;
    final buf = StringBuffer();
    for (final part in parts) {
      if (part is Map && part['text'] != null) {
        buf.write(part['text'].toString());
      }
    }
    final result = buf.toString().trim();
    if (result.isEmpty) {
      throw const GeminiApiException('Gemini AI trả về văn bản rỗng.');
    }
    return result;
  }
}
