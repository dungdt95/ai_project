import 'package:flutter_test/flutter_test.dart';
import 'package:voice_minutes_app/core/services/export_service.dart';
import 'package:voice_minutes_app/models/action_item.dart';
import 'package:voice_minutes_app/models/meeting.dart';
import 'package:voice_minutes_app/models/meeting_bookmark.dart';
import 'package:voice_minutes_app/models/meeting_status.dart';
import 'package:voice_minutes_app/models/meeting_summary.dart';
import 'package:voice_minutes_app/models/transcript_segment.dart';

void main() {
  test('ExportService formats structured Vietnamese Markdown cleanly', () {
    final service = ExportService();
    final meeting = Meeting(
      id: 'm_exp',
      title: 'Họp Review Kiến trúc Mobile',
      createdAt: DateTime(2026, 12, 3, 9, 30),
      durationMs: 125000,
      detectedLanguages: const ['vi', 'ja', 'en'],
      tags: const ['Công việc'],
      status: MeetingStatus.done,
      summary: const MeetingSummary(
        overview: 'Đội kỹ thuật thống nhất chuyển sang Gemini 2.5 Flash.',
        keyPoints: ['Pipeline upload resumable', 'VAD nghe dịch trực tiếp'],
        decisions: ['Áp dụng SQLite offline-first'],
        openQuestions: ['Kiểm thử thời lượng pin 2 tiếng'],
      ),
    );

    const segments = [
      TranscriptSegment(
        id: 's1',
        meetingId: 'm_exp',
        seq: 0,
        speakerLabel: 'Tanaka-san',
        startMs: 5000,
        endMs: 12000,
        languageCode: 'ja',
        originalText: 'よろしくお願いいたします。',
        reading: 'よろしくおねがいいたします。',
        viText: 'Rất mong được hợp tác cùng mọi người.',
      ),
      TranscriptSegment(
        id: 's2',
        meetingId: 'm_exp',
        seq: 1,
        speakerLabel: 'Anh Minh',
        startMs: 13000,
        endMs: 18000,
        languageCode: 'vi',
        originalText: 'Chúng tôi sẽ gửi bản build vào thứ Sáu.',
        viText: 'Chúng tôi sẽ gửi bản build vào thứ Sáu.',
      ),
    ];

    const actionItems = [
      ActionItem(
        id: 'a1',
        meetingId: 'm_exp',
        assignee: 'Anh Minh',
        task: 'Hoàn thiện màn hình Live Subtitle',
        dueDate: '2026-12-06',
        isCompleted: true,
      ),
    ];

    const bookmarks = [
      MeetingBookmark(
        id: 'b1',
        meetingId: 'm_exp',
        timestampMs: 65000,
        note: 'Chốt deadline release',
      ),
    ];

    final md = service.formatMeetingMarkdown(
      meeting,
      segments,
      actionItems,
      bookmarks: bookmarks,
      includeReading: true,
    );

    expect(md, contains('# Họp Review Kiến trúc Mobile'));
    expect(md, contains('**Ngôn ngữ:** VI, JA, EN'));
    expect(md, contains('## 1. Tóm tắt nhanh'));
    expect(md, contains('## 2. Nội dung thảo luận chính'));
    expect(md, contains('## 3. Quyết định đã chốt'));
    expect(md, contains('## 4. Đầu việc cần làm (Action Items)'));
    expect(
      md,
      contains(
        '- [x] **Anh Minh**: Hoàn thiện màn hình Live Subtitle *(Hạn: 2026-12-06)*',
      ),
    );
    expect(md, contains('## 5. Vấn đề còn bỏ ngỏ'));
    expect(md, contains('`[01:05]` Chốt deadline release'));
    expect(md, contains('**[00:05] Tanaka-san (JA)**'));
    expect(md, contains('_よろしくおねがいいたします。_'));
    expect(md, contains('> Tiếng Việt: Rất mong được hợp tác cùng mọi người.'));

    final mdNoReading = service.formatMeetingMarkdown(
      meeting,
      segments,
      actionItems,
      includeReading: false,
    );
    expect(mdNoReading, isNot(contains('_よろしくおねがいいたします。_')));
  });
}
