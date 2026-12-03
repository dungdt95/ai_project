import 'package:flutter_test/flutter_test.dart';
import 'package:voice_minutes_app/core/services/gemini_live_translate_service.dart';
import 'package:voice_minutes_app/models/action_item.dart';
import 'package:voice_minutes_app/models/app_settings.dart';
import 'package:voice_minutes_app/models/live_turn.dart';
import 'package:voice_minutes_app/models/meeting.dart';
import 'package:voice_minutes_app/models/meeting_analysis_result.dart';
import 'package:voice_minutes_app/models/meeting_bookmark.dart';
import 'package:voice_minutes_app/models/meeting_chat_message.dart';
import 'package:voice_minutes_app/models/meeting_status.dart';
import 'package:voice_minutes_app/models/meeting_summary.dart';
import 'package:voice_minutes_app/models/transcript_segment.dart';

void main() {
  group('Models serialization roundtrips', () {
    test('Meeting & MeetingSummary JSON and SQLite Map roundtrip', () {
      final created = DateTime(2026, 12, 3, 14, 30);
      final meeting = Meeting(
        id: 'm1',
        title: 'Họp sprint Q4 với đối tác Nhật',
        createdAt: created,
        durationMs: 185000,
        audioPath: '/tmp/m1.m4a',
        detectedLanguages: const ['vi', 'ja', 'en'],
        tags: const ['Công việc', 'Đối tác'],
        status: MeetingStatus.done,
        isStarred: true,
        summary: const MeetingSummary(
          overview: 'Chốt tiến độ bản Beta và ngân sách server.',
          keyPoints: ['Tiến độ API', 'Tối ưu database'],
          decisions: ['Giao bản Beta vào 15/12'],
          openQuestions: ['Ngân sách production'],
          actionItems: [
            ActionItem(
              id: 'a1',
              meetingId: 'm1',
              assignee: 'Tanaka-san',
              task: 'Xác nhận spec API',
              dueDate: '2026-12-08',
              isCompleted: true,
            ),
          ],
        ),
      );

      final fromJson = Meeting.fromJson(meeting.toJson());
      expect(fromJson.id, meeting.id);
      expect(fromJson.title, meeting.title);
      expect(fromJson.detectedLanguages, ['vi', 'ja', 'en']);
      expect(fromJson.status, MeetingStatus.done);
      expect(fromJson.isStarred, isTrue);
      expect(fromJson.summary?.overview, meeting.summary?.overview);
      expect(fromJson.summary?.actionItems.single.isCompleted, isTrue);

      final fromMap = Meeting.fromMap(meeting.toMap());
      expect(fromMap.id, meeting.id);
      expect(fromMap.tags, ['Công việc', 'Đối tác']);
      expect(fromMap.summary?.decisions, ['Giao bản Beta vào 15/12']);
    });

    test('TranscriptSegment handles Japanese reading & copyWith', () {
      const seg = TranscriptSegment(
        id: 's1',
        meetingId: 'm1',
        seq: 0,
        speakerLabel: 'Người nói 1',
        startMs: 1200,
        endMs: 5400,
        languageCode: 'ja',
        originalText: '本日はお時間をいただきありがとうございます。',
        reading: 'ほんじつはおじかんをいただきありがとうございます。',
        viText: 'Cảm ơn mọi người đã dành thời gian hôm nay.',
      );

      final copy = seg.copyWith(speakerLabel: 'Tanaka-san');
      expect(copy.speakerLabel, 'Tanaka-san');
      expect(copy.reading, seg.reading);

      final decoded = TranscriptSegment.fromMap(copy.toMap());
      expect(decoded.languageCode, 'ja');
      expect(decoded.reading, seg.reading);
      expect(decoded.startMs, 1200);
    });

    test('Bookmark, ChatMessage, LiveTurn & AppSettings roundtrip', () {
      const bm = MeetingBookmark(
        id: 'b1',
        meetingId: 'm1',
        timestampMs: 45000,
        note: 'Chốt deadline',
      );
      expect(MeetingBookmark.fromMap(bm.toMap()).note, 'Chốt deadline');

      final chat = MeetingChatMessage(
        id: 'c1',
        meetingId: 'm1',
        role: 'assistant',
        content: 'Khách hàng chốt ngày 15/12.',
        createdAt: DateTime(2026, 12, 3, 15, 0),
      );
      expect(MeetingChatMessage.fromMap(chat.toMap()).isUser, isFalse);

      final turn = LiveTurn(
        id: 't1',
        speakerSide: 'left',
        detectedLang: 'vi',
        targetLang: 'ja',
        originalText: 'Xin chào anh Tanaka.',
        reading: 'たなかさん、こんにちは。',
        translatedText: '田中さん、こんにちは。',
        createdAt: DateTime(2026, 12, 3, 15, 5),
      );
      expect(LiveTurn.fromJson(turn.toJson()).reading, 'たなかさん、こんにちは。');

      const settings = AppSettings(
        geminiApiKey: 'test-key-123',
        defaultLanguagePair: LanguagePair.jaEn,
        japanesePoliteness: JapanesePoliteness.casual,
        showJapaneseReading: false,
        autoPlayTts: true,
        customGlossary: ['Tanaka-san', 'K8s'],
        themePreference: AppThemePreference.dark,
      );
      final roundtripSettings = AppSettings.fromJson(settings.toJson());
      expect(roundtripSettings.geminiApiKey, 'test-key-123');
      expect(roundtripSettings.defaultLanguagePair, LanguagePair.jaEn);
      expect(roundtripSettings.japanesePoliteness, JapanesePoliteness.casual);
      expect(roundtripSettings.showJapaneseReading, isFalse);
      expect(roundtripSettings.autoPlayTts, isTrue);
      expect(roundtripSettings.customGlossary, ['Tanaka-san', 'K8s']);
      expect(roundtripSettings.themePreference, AppThemePreference.dark);
    });
  });

  group('Gemini JSON parsing edge cases', () {
    test('strips markdown code fences and parses Japanese reading & fractional seconds', () {
      const rawGeminiResponse = '''
```json
{
  "suggestedTitle": "Họp chốt phạm vi Q4",
  "detectedLanguages": ["ja", "en", "vi"],
  "summaryVi": {
    "overview": "Hai bên đã thống nhất lộ trình bàn giao và phân chia đầu việc.",
    "keyPoints": ["Chủ đề 1: API", "Chủ đề 2: Deploy"],
    "decisions": ["Chốt release 15/12"],
    "actionItems": [
      {
        "assignee": "Người nói 1",
        "task": "Gửi tài liệu Swagger",
        "dueDate": "2026-12-08"
      }
    ],
    "openQuestions": ["Chi phí AWS Production"]
  },
  "segments": [
    {
      "speaker": "Người nói 1",
      "startSeconds": 0.5,
      "endSeconds": 12.25,
      "language": "ja",
      "originalText": "見積もりを今週中に送ります。",
      "reading": "みつもりをごんしゅうちゅうにおくります。",
      "viText": "Tôi sẽ gửi báo giá trong tuần này."
    },
    {
      "speaker": "Người nói 2",
      "startSeconds": 13,
      "endSeconds": 20,
      "language": "en",
      "originalText": "Sounds good, let's review it on Friday.",
      "viText": "Nghe ổn đấy, thứ Sáu mình cùng xem lại nhé."
    }
  ]
}
```
''';

      final parsed = MeetingAnalysisResult.parseGeminiJson(
        rawGeminiResponse,
        meetingId: 'meeting_99',
      );

      expect(parsed.suggestedTitle, 'Họp chốt phạm vi Q4');
      expect(parsed.detectedLanguages, ['ja', 'en', 'vi']);
      expect(parsed.summary.decisions, ['Chốt release 15/12']);
      expect(parsed.actionItems.single.meetingId, 'meeting_99');
      expect(parsed.actionItems.single.dueDate, '2026-12-08');
      expect(parsed.segments.length, 2);
      expect(parsed.segments[0].startMs, 500);
      expect(parsed.segments[0].endMs, 12250);
      expect(
        parsed.segments[0].reading,
        'みつもりをごんしゅうちゅうにおくります。',
      );
      expect(parsed.segments[1].reading, isNull);
    });

    test('handles missing optional fields and infers detectedLanguages cleanly', () {
      const partialJson = '''
      {
        "summaryVi": {
          "overview": "Tóm tắt ngắn gọn.",
          "actionItems": [
            {"assignee": null, "task": "Kiểm tra lại log"}
          ]
        },
        "segments": [
          {
            "startSeconds": 0,
            "endSeconds": 5,
            "language": "Japanese",
            "originalText": "よろしくお願いします。",
            "viText": "Rất mong được hợp tác."
          }
        ]
      }
      ''';

      final parsed = MeetingAnalysisResult.parseGeminiJson(
        partialJson,
        meetingId: 'm_partial',
        fallbackTitle: 'Cuộc họp mặc định',
      );

      expect(parsed.suggestedTitle, 'Cuộc họp mặc định');
      expect(parsed.detectedLanguages, ['ja']);
      expect(parsed.summary.keyPoints, isEmpty);
      expect(parsed.summary.decisions, isEmpty);
      expect(parsed.summary.openQuestions, isEmpty);
      expect(parsed.actionItems.single.assignee, 'Chưa phân công');
      expect(parsed.actionItems.single.dueDate, isNull);
      expect(parsed.segments.single.speakerLabel, 'Người nói 1');
      expect(parsed.segments.single.languageCode, 'ja');
    });

    test('LiveTranslateOutput strips fences and normalizes codes', () {
      const raw = '''```json
      {
        "detectedLang": "ja-JP",
        "targetLang": "vi-VN",
        "originalText": "お疲れ様です。",
        "reading": "おつかれさまです。",
        "translatedText": "Anh/chị đã vất vả rồi ạ."
      }
      ```''';

      final output = LiveTranslateOutput.fromRawJson(raw);
      expect(output.detectedLang, 'ja');
      expect(output.targetLang, 'vi');
      expect(output.reading, 'おつかれさまです。');
      expect(output.translatedText, 'Anh/chị đã vất vả rồi ạ.');
    });
  });
}
