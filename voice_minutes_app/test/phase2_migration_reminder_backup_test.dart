import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:voice_minutes_app/core/database/app_database.dart';
import 'package:voice_minutes_app/core/database/meeting_repository.dart';
import 'package:voice_minutes_app/core/services/backup_service.dart';
import 'package:voice_minutes_app/core/services/notification_service.dart';
import 'package:voice_minutes_app/core/services/settings_service.dart';
import 'package:voice_minutes_app/models/action_item.dart';
import 'package:voice_minutes_app/models/app_settings.dart';
import 'package:voice_minutes_app/models/meeting.dart';
import 'package:voice_minutes_app/models/meeting_bookmark.dart';
import 'package:voice_minutes_app/models/meeting_chat_message.dart';
import 'package:voice_minutes_app/models/meeting_status.dart';
import 'package:voice_minutes_app/models/meeting_summary.dart';
import 'package:voice_minutes_app/models/transcript_segment.dart';

void main() {
  sqfliteFfiInit();

  test('SQLite v1 -> v2 migration preserves data and adds reminder_at',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('vm_migrate_test_');
    final dbPath = p.join(tempDir.path, 'legacy_v1.db');

    // Tạo DB schema v1 (không có cột reminder_at trong action_items)
    final v1Db = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE meetings (
              id TEXT PRIMARY KEY,
              title TEXT NOT NULL,
              created_at INTEGER NOT NULL,
              duration_ms INTEGER NOT NULL,
              audio_path TEXT,
              detected_languages TEXT NOT NULL,
              tags TEXT NOT NULL,
              status TEXT NOT NULL,
              summary_json TEXT,
              is_starred INTEGER NOT NULL DEFAULT 0,
              error_message TEXT
            )
          ''');
          await db.execute('''
            CREATE TABLE transcript_segments (
              id TEXT PRIMARY KEY,
              meeting_id TEXT NOT NULL,
              seq INTEGER NOT NULL,
              speaker_label TEXT NOT NULL,
              start_ms INTEGER NOT NULL,
              end_ms INTEGER NOT NULL,
              language_code TEXT NOT NULL,
              original_text TEXT NOT NULL,
              reading TEXT,
              vi_text TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE action_items (
              id TEXT PRIMARY KEY,
              meeting_id TEXT NOT NULL,
              assignee TEXT NOT NULL,
              task TEXT NOT NULL,
              due_date TEXT,
              is_completed INTEGER NOT NULL DEFAULT 0
            )
          ''');
          await db.execute('''
            CREATE TABLE meeting_bookmarks (
              id TEXT PRIMARY KEY,
              meeting_id TEXT NOT NULL,
              timestamp_ms INTEGER NOT NULL,
              note TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE meeting_chats (
              id TEXT PRIMARY KEY,
              meeting_id TEXT NOT NULL,
              role TEXT NOT NULL,
              content TEXT NOT NULL,
              created_at INTEGER NOT NULL
            )
          ''');
        },
      ),
    );

    await v1Db.insert('meetings', {
      'id': 'm_v1',
      'title': 'Cuộc họp từ v1',
      'created_at': DateTime(2026, 12, 1).millisecondsSinceEpoch,
      'duration_ms': 45000,
      'detected_languages': '["vi"]',
      'tags': '["Công việc"]',
      'status': 'done',
      'is_starred': 0,
    });
    await v1Db.insert('action_items', {
      'id': 'ai_v1',
      'meeting_id': 'm_v1',
      'assignee': 'Minh',
      'task': 'Gửi báo cáo tuần',
      'due_date': '2026-12-05',
      'is_completed': 0,
    });
    await v1Db.close();

    // Mở lại qua AppDatabase (version 2) -> chạy onUpgrade
    final migratedDb = await AppDatabase.open(
      dbPath: dbPath,
      factory: databaseFactoryFfi,
    );
    final repo = MeetingRepository(migratedDb);

    final meeting = await repo.getMeetingById('m_v1');
    expect(meeting?.title, 'Cuộc họp từ v1');

    final reminderTime = DateTime(2026, 12, 5, 9, 0);
    await repo.updateActionItemReminder('ai_v1', reminderTime);

    final items = await repo.getActionItems('m_v1');
    expect(items.single.reminderAt, reminderTime);

    // Tick hoàn thành -> tự động xóa reminderAt trong DB
    await repo.toggleActionItem('ai_v1');
    final completedItems = await repo.getActionItems('m_v1');
    expect(completedItems.single.isCompleted, isTrue);
    expect(completedItems.single.reminderAt, isNull);

    await migratedDb.close();
    await tempDir.delete(recursive: true);
  });

  test('NotificationService derives deterministic positive IDs', () {
    final id1 = NotificationService.notificationIdFor('action_item_abc');
    final id2 = NotificationService.notificationIdFor('action_item_abc');
    final id3 = NotificationService.notificationIdFor('action_item_xyz');
    expect(id1, equals(id2));
    expect(id1, greaterThan(0));
    expect(id1, isNot(equals(id3)));
  });

  test(
      'BackupService exports/imports safely without exposing or overwriting geminiApiKey',
      () async {
    SharedPreferences.setMockInitialValues({});
    final settingsService = SettingsService();
    const secretSourceKey = 'fake-test-key-should-never-appear-in-backup';

    await settingsService.save(
      const AppSettings(
        geminiApiKey: secretSourceKey,
        defaultLanguagePair: LanguagePair.jaEn,
        japanesePoliteness: JapanesePoliteness.casual,
        showJapaneseReading: false,
        autoPlayTts: true,
        customGlossary: ['Tanaka-san', 'VertexAI'],
        themePreference: AppThemePreference.dark,
      ),
    );

    final sourceDb = await AppDatabase.open(
      dbPath: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    final sourceRepo = MeetingRepository(sourceDb);

    final reminderAt = DateTime(2026, 12, 10, 9, 30);
    await sourceRepo.createMeeting(
      Meeting(
        id: 'm_bak_1',
        title: 'Họp Sao Lưu Q4',
        createdAt: DateTime(2026, 12, 3, 14, 0),
        durationMs: 90000,
        detectedLanguages: const ['vi', 'ja'],
        tags: const ['Đối tác'],
        status: MeetingStatus.done,
        isStarred: true,
        summary: const MeetingSummary(
          overview: 'Thống nhất phương án backup dữ liệu.',
          decisions: ['Mã hóa hoặc tách API key khỏi backup'],
        ),
      ),
      segments: const [
        TranscriptSegment(
          id: 'seg_bak_1',
          meetingId: 'm_bak_1',
          seq: 0,
          speakerLabel: 'Tanaka-san',
          startMs: 0,
          endMs: 5000,
          languageCode: 'ja',
          originalText: 'バックアップを確認しましょう。',
          reading: 'ばっくあっぷをかくにんしましょう。',
          viText: 'Hãy kiểm tra việc sao lưu nhé.',
        ),
      ],
      actionItems: [
        ActionItem(
          id: 'ai_bak_1',
          meetingId: 'm_bak_1',
          assignee: 'Minh',
          task: 'Test restore dữ liệu',
          dueDate: '2026-12-10',
          reminderAt: reminderAt,
        ),
      ],
      bookmarks: const [
        MeetingBookmark(
          id: 'bm_bak_1',
          meetingId: 'm_bak_1',
          timestampMs: 12000,
          note: 'Lưu ý bảo mật',
        ),
      ],
    );
    await sourceRepo.addChatMessage(
      MeetingChatMessage(
        id: 'chat_bak_1',
        meetingId: 'm_bak_1',
        role: 'user',
        content: 'Có xuất API key không?',
        createdAt: DateTime(2026, 12, 3, 14, 5),
      ),
    );

    final sourceBackup = BackupService(
      repository: sourceRepo,
      settingsService: settingsService,
    );
    final exportedJson = await sourceBackup.exportBackupJson();

    // Tuyệt đối không lộ API key trong file backup
    expect(exportedJson, isNot(contains(secretSourceKey)));
    expect(exportedJson, isNot(contains('geminiApiKey')));
    final decoded = jsonDecode(exportedJson) as Map<String, dynamic>;
    expect(decoded['schemaVersion'], BackupService.currentSchemaVersion);

    // Khôi phục sang máy đích đang có dữ liệu khác + API key cục bộ khác
    const targetLocalKey = 'fake-target-device-key-keep-intact';
    await settingsService.save(
      const AppSettings(geminiApiKey: targetLocalKey),
    );

    final targetDb = await AppDatabase.open(
      dbPath: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    final targetRepo = MeetingRepository(targetDb);
    await targetRepo.createMeeting(
      Meeting(
        id: 'm_existing',
        title: 'Cuộc họp sẵn có trên máy đích',
        createdAt: DateTime(2026, 12, 2),
        durationMs: 30000,
        status: MeetingStatus.recorded,
      ),
    );

    final targetBackup = BackupService(
      repository: targetRepo,
      settingsService: settingsService,
    );
    final restoreResult = await targetBackup.importBackupJson(exportedJson);

    expect(restoreResult.meetingsCount, 1);
    expect(restoreResult.segmentsCount, 1);
    expect(restoreResult.actionItemsCount, 1);
    expect(restoreResult.bookmarksCount, 1);
    expect(restoreResult.chatsCount, 1);

    // Dữ liệu cũ không bị xóa & dữ liệu backup được hợp nhất đầy đủ
    expect(await targetRepo.getMeetingById('m_existing'), isNotNull);
    final restoredMeeting = await targetRepo.getMeetingById('m_bak_1');
    expect(restoredMeeting?.title, 'Họp Sao Lưu Q4');
    expect(
      (await targetRepo.getActionItems('m_bak_1')).single.reminderAt,
      reminderAt,
    );
    expect((await targetRepo.getBookmarks('m_bak_1')).single.note, 'Lưu ý bảo mật');
    expect((await targetRepo.getChatMessages('m_bak_1')).length, 1);

    // FTS5 search hoạt động trên dữ liệu vừa restore
    expect((await targetRepo.getMeetings(query: 'Sao Lưu')).length, 1);

    // API key máy đích được giữ nguyên, cài đặt không mật được khôi phục
    final restoredSettings = await settingsService.load();
    expect(restoredSettings.geminiApiKey, targetLocalKey);
    expect(restoredSettings.defaultLanguagePair, LanguagePair.jaEn);
    expect(restoredSettings.japanesePoliteness, JapanesePoliteness.casual);
    expect(restoredSettings.customGlossary, ['Tanaka-san', 'VertexAI']);
    expect(restoredSettings.themePreference, AppThemePreference.dark);

    await sourceDb.close();
    await targetDb.close();
  });
}
