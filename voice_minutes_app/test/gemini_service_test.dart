import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:voice_minutes_app/core/services/gemini_error.dart';
import 'package:voice_minutes_app/core/services/gemini_live_translate_service.dart';
import 'package:voice_minutes_app/core/services/gemini_meeting_service.dart';
import 'package:voice_minutes_app/models/app_settings.dart';
import 'package:voice_minutes_app/models/live_turn.dart';
import 'package:voice_minutes_app/models/meeting.dart';
import 'package:voice_minutes_app/models/meeting_chat_message.dart';

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return handler(options);
  }
}

ResponseBody _jsonResponse(
  Object body, {
  int statusCode = 200,
  Map<String, List<String>> headers = const {},
}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
      ...headers,
    },
  );
}

void main() {
  group('GeminiMeetingService & GeminiLiveTranslateService', () {
    test('testConnection throws friendly Vietnamese error when API key is empty',
        () async {
      final service = GeminiMeetingService(dio: Dio());
      expect(
        () => service.testConnection('  '),
        throwsA(
          isA<GeminiApiException>().having(
            (e) => e.message,
            'message',
            contains('API Key'),
          ),
        ),
      );
    });

    test('testConnection succeeds on HTTP 200 and maps 403 nicely', () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://generativelanguage.googleapis.com'));
      dio.httpClientAdapter = _MockAdapter((options) async {
        if (options.queryParameters['key'] == 'good-key') {
          return _jsonResponse({'name': 'models/gemini-2.5-flash'});
        }
        return _jsonResponse(
          {
            'error': {'message': 'API key not valid'},
          },
          statusCode: 403,
        );
      });

      final service = GeminiMeetingService(dio: dio);
      expect(await service.testConnection('good-key'), isTrue);
      expect(
        () => service.testConnection('bad-key'),
        throwsA(
          isA<GeminiApiException>().having(
            (e) => e.statusCode,
            'statusCode',
            403,
          ),
        ),
      );
    });

    test('analyzeMeetingAudio uploads via File API and parses structured JSON',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('vm_gemini_test_');
      final audioFile = File(p.join(tempDir.path, 'meeting.m4a'));
      await audioFile.writeAsBytes(List<int>.filled(1024, 7));

      final dio = Dio(BaseOptions(baseUrl: 'https://generativelanguage.googleapis.com'));
      dio.httpClientAdapter = _MockAdapter((options) async {
        if (options.path == '/upload/v1beta/files') {
          return _jsonResponse(
            {},
            headers: {
              'x-goog-upload-url': [
                'https://generativelanguage.googleapis.com/upload/v1beta/files?upload_id=abc',
              ],
            },
          );
        }
        if (options.uri.toString().contains('upload_id=abc')) {
          return _jsonResponse({
            'file': {
              'name': 'files/mock123',
              'uri': 'https://generativelanguage.googleapis.com/v1beta/files/mock123',
              'state': 'ACTIVE',
            },
          });
        }
        if (options.path.contains(':generateContent')) {
          return _jsonResponse({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {
                      'text': jsonEncode({
                        'suggestedTitle': 'Họp triển khai Cloud',
                        'detectedLanguages': ['vi', 'ja'],
                        'summaryVi': {
                          'overview': 'Chốt kế hoạch triển khai tuần này.',
                          'keyPoints': ['Cấu hình server'],
                          'decisions': ['Dùng region Tokyo'],
                          'actionItems': [
                            {
                              'assignee': 'Minh',
                              'task': 'Tạo Terraform script',
                              'dueDate': '2026-12-09',
                            },
                          ],
                          'openQuestions': [],
                        },
                        'segments': [
                          {
                            'speaker': 'Người nói 1',
                            'startSeconds': 0,
                            'endSeconds': 6,
                            'language': 'ja',
                            'originalText': '東京リージョンにしましょう。',
                            'reading': 'とうきょうりーじょんにしましょう。',
                            'viText': 'Hãy chọn region Tokyo nhé.',
                          },
                        ],
                      }),
                    },
                  ],
                },
              },
            ],
          });
        }
        return _jsonResponse({}, statusCode: 404);
      });

      final service = GeminiMeetingService(dio: dio);
      final meeting = Meeting(
        id: 'm_ai',
        title: 'Bản nháp',
        createdAt: DateTime(2026, 12, 3),
        durationMs: 6000,
        audioPath: audioFile.path,
      );

      final result = await service.analyzeMeetingAudio(
        apiKey: 'good-key',
        meeting: meeting,
        glossary: const ['Terraform'],
      );

      expect(result.suggestedTitle, 'Họp triển khai Cloud');
      expect(result.detectedLanguages, ['vi', 'ja']);
      expect(result.summary.decisions, ['Dùng region Tokyo']);
      expect(result.segments.single.reading, 'とうきょうりーじょんにしましょう。');
      expect(result.actionItems.single.assignee, 'Minh');

      // Test askMeetingQuestion
      final answer = await service.askMeetingQuestion(
        apiKey: 'good-key',
        meeting: meeting.copyWith(summary: result.summary),
        segments: result.segments,
        history: [
          MeetingChatMessage(
            id: 'c1',
            meetingId: 'm_ai',
            role: 'user',
            content: 'Region nào?',
            createdAt: DateTime(2026, 12, 3),
          ),
        ],
        question: 'Ai làm Terraform?',
      );
      expect(answer, isNotEmpty);

      await tempDir.delete(recursive: true);
    });

    test('GeminiLiveTranslateService includes Keigo & recent context in prompt',
        () async {
      Map<String, dynamic>? capturedBody;
      final dio = Dio(BaseOptions(baseUrl: 'https://generativelanguage.googleapis.com'));
      dio.httpClientAdapter = _MockAdapter((options) async {
        capturedBody = options.data as Map<String, dynamic>?;
        return _jsonResponse({
          'candidates': [
            {
              'content': {
                'parts': [
                  {
                    'text': jsonEncode({
                      'detectedLang': 'vi',
                      'targetLang': 'ja',
                      'originalText': 'Vâng, tôi đã hiểu ạ.',
                      'reading': 'はい、しょうちいたしました。',
                      'translatedText': 'はい、承知いたしました。',
                    }),
                  },
                ],
              },
            },
          ],
        });
      });

      final liveService = GeminiLiveTranslateService(dio: dio);
      final output = await liveService.translateText(
        apiKey: 'good-key',
        text: 'Vâng, tôi đã hiểu ạ.',
        languagePair: LanguagePair.viJa,
        japanesePoliteness: JapanesePoliteness.keigo,
        includeReading: true,
        glossary: const ['Tanaka-san'],
        recentTurns: [
          LiveTurn(
            id: 't0',
            speakerSide: 'right',
            detectedLang: 'ja',
            targetLang: 'vi',
            originalText: '明日の10時にお願いします。',
            translatedText: 'Hẹn lúc 10 giờ sáng mai nhé.',
            createdAt: DateTime(2026, 12, 3),
          ),
        ],
      );

      expect(output, isNotNull);
      expect(output!.translatedText, 'はい、承知いたしました。');
      final sentPrompt =
          capturedBody?['contents'][0]['parts'][0]['text'] as String;
      expect(sentPrompt, contains('Keigo'));
      expect(sentPrompt, contains('Tanaka-san'));
      expect(sentPrompt, contains('Hẹn lúc 10 giờ sáng mai nhé.'));
    });
  });
}
