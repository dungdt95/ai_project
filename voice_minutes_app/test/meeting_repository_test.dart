import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:voice_minutes_app/core/database/app_database.dart';
import 'package:voice_minutes_app/core/database/meeting_repository.dart';
import 'package:voice_minutes_app/models/action_item.dart';
import 'package:voice_minutes_app/models/meeting.dart';
import 'package:voice_minutes_app/models/meeting_analysis_result.dart';
import 'package:voice_minutes_app/models/meeting_bookmark.dart';
import 'package:voice_minutes_app/models/meeting_chat_message.dart';
import 'package:voice_minutes_app/models/meeting_status.dart';
import 'package:voice_minutes_app/models/meeting_summary.dart';
import 'package:voice_minutes_app/models/transcript_segment.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase appDb;
  late MeetingRepository repo;

  setUp(() async {
    appDb = await AppDatabase.open(
      dbPath: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    repo = MeetingRepository(appDb);
  });

  tearDown(() async {
    await appDb.close();
  });

  test('CRUD, analysis save, speaker batch-rename, action toggle, and search',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('vm_repo_test_');
    final audioFile = File(p.join(tempDir.path, 'sample.m4a'));
    await audioFile.writeAsBytes([1, 2, 3, 4]);

    final meeting = Meeting(
      id: 'm1',
      title: 'Bản nháp ghi âm',
      createdAt: DateTime(2026, 12, 3, 10, 0),
      durationMs: 60000,
      audioPath: audioFile.path,
      tags: const ['Đối tác'],
      status: MeetingStatus.recorded,
    );

    await repo.createMeeting(
      meeting,
      bookmarks: const [
        MeetingBookmark(
          id: 'bm1',
          meetingId: 'm1',
          timestampMs: 15000,
          note: 'Chốt giá với khách',
        ),
      ],
    );

    final fetched = await repo.getMeetingById('m1');
    expect(fetched, isNotNull);
    expect(fetched!.status, MeetingStatus.recorded);
    expect((await repo.getBookmarks('m1')).single.note, 'Chốt giá với khách');

    // Lưu kết quả AI
    const result = MeetingAnalysisResult(
      suggestedTitle: 'Họp báo giá dự án ERP',
      detectedLanguages: ['ja', 'vi'],
      summary: MeetingSummary(
        overview: 'Thống nhất báo giá và lịch bàn giao.',
        keyPoints: ['Chốt module kế toán'],
        decisions: ['Ký hợp đồng tuần tới'],
        openQuestions: ['Hạ tầng cloud'],
        actionItems: [
          ActionItem(
            id: 'ai1',
            meetingId: 'm1',
            assignee: 'Người nói 1',
            task: 'Gửi hợp đồng bản nháp',
            dueDate: '2026-12-10',
          ),
        ],
      ),
      segments: [
        TranscriptSegment(
          id: 'seg1',
          meetingId: 'm1',
          seq: 0,
          speakerLabel: 'Người nói 1',
          startMs: 0,
          endMs: 8000,
          languageCode: 'ja',
          originalText: '田中さんと見積もりを確認しました。',
          reading: 'たなかさんとみつもりを確認しました。',
          viText: 'Tôi đã xác nhận báo giá với anh Tanaka.',
        ),
        TranscriptSegment(
          id: 'seg2',
          meetingId: 'm1',
          seq: 1,
          speakerLabel: 'Người nói 1',
          startMs: 9000,
          endMs: 14000,
          languageCode: 'vi',
          originalText: 'Tuần sau chúng ta ký hợp đồng nhé.',
          viText: 'Tuần sau chúng ta ký hợp đồng nhé.',
        ),
      ],
      actionItems: [
        ActionItem(
          id: 'ai1',
          meetingId: 'm1',
          assignee: 'Người nói 1',
          task: 'Gửi hợp đồng bản nháp',
          dueDate: '2026-12-10',
        ),
      ],
    );

    await repo.saveAnalysisResult('m1', result);

    final afterAi = await repo.getMeetingById('m1');
    expect(afterAi!.title, 'Họp báo giá dự án ERP');
    expect(afterAi.status, MeetingStatus.done);

    // Đổi tên speaker hàng loạt
    await repo.renameSpeaker(
      'm1',
      oldSpeakerLabel: 'Người nói 1',
      newSpeakerLabel: 'Tanaka-san',
    );
    final segments = await repo.getSegments('m1');
    expect(segments.every((s) => s.speakerLabel == 'Tanaka-san'), isTrue);
    final actions = await repo.getActionItems('m1');
    expect(actions.single.assignee, 'Tanaka-san');

    // Tick hoàn thành action item & gắn sao
    final completed = await repo.toggleActionItem('ai1');
    expect(completed, isTrue);
    expect((await repo.getActionItems('m1')).single.isCompleted, isTrue);

    final starred = await repo.toggleStar('m1');
    expect(starred, isTrue);

    // Tìm kiếm theo tiêu đề, từ khóa tiếng Việt trong transcript, và substring tiếng Nhật
    expect((await repo.getMeetings(query: 'ERP')).length, 1);
    expect((await repo.getMeetings(query: 'xác nhận báo giá')).length, 1);
    expect((await repo.getMeetings(query: '見積もり')).length, 1);
    expect((await repo.getMeetings(tag: 'Đối tác', starredOnly: true)).length, 1);
    expect((await repo.getMeetings(tag: 'Gia đình')).length, 0);

    // Lưu lịch sử Hỏi AI
    await repo.addChatMessage(
      MeetingChatMessage(
        id: 'c1',
        meetingId: 'm1',
        role: 'user',
        content: 'Khi nào ký hợp đồng?',
        createdAt: DateTime(2026, 12, 3, 11, 0),
      ),
    );
    expect((await repo.getChatMessages('m1')).length, 1);
    await repo.clearChatMessages('m1');
    expect(await repo.getChatMessages('m1'), isEmpty);

    // Xóa cuộc họp kèm file audio
    await repo.deleteMeeting('m1');
    expect(await repo.getMeetingById('m1'), isNull);
    expect(await repo.getSegments('m1'), isEmpty);
    expect(await audioFile.exists(), isFalse);

    await tempDir.delete(recursive: true);
  });
}
