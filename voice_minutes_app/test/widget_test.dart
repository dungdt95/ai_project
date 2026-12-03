import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:voice_minutes_app/app.dart';
import 'package:voice_minutes_app/core/database/meeting_repository.dart';
import 'package:voice_minutes_app/core/providers/app_providers.dart';
import 'package:voice_minutes_app/core/services/audio_player_service.dart';
import 'package:voice_minutes_app/core/services/audio_recorder_service.dart';
import 'package:voice_minutes_app/core/services/gemini_live_websocket_service.dart';
import 'package:voice_minutes_app/core/services/notification_service.dart';
import 'package:voice_minutes_app/core/services/tts_service.dart';
import 'package:voice_minutes_app/features/settings/settings_screen.dart';
import 'package:voice_minutes_app/models/action_item.dart';
import 'package:voice_minutes_app/models/app_settings.dart';
import 'package:voice_minutes_app/models/meeting.dart';
import 'package:voice_minutes_app/models/meeting_analysis_result.dart';
import 'package:voice_minutes_app/models/meeting_bookmark.dart';
import 'package:voice_minutes_app/models/meeting_chat_message.dart';
import 'package:voice_minutes_app/models/meeting_status.dart';
import 'package:voice_minutes_app/models/meeting_summary.dart';
import 'package:voice_minutes_app/models/transcript_segment.dart';

class _FakeAudioPlayerService implements AudioPlayerService {
  @override
  Stream<Duration> get positionStream => const Stream.empty();

  @override
  Stream<Duration?> get durationStream => const Stream.empty();

  @override
  Stream<bool> get playingStream => const Stream.empty();

  @override
  Stream<double> get speedStream => const Stream.empty();

  @override
  Stream<PlayerState> get playerStateStream => const Stream.empty();

  @override
  Duration get currentPosition => Duration.zero;

  @override
  Duration? get currentDuration => Duration.zero;

  @override
  bool get isPlaying => false;

  @override
  double get currentSpeed => 1.0;

  @override
  Future<Duration?> loadFile(String filePath) async => Duration.zero;

  @override
  Future<void> pause() async {}

  @override
  Future<void> play() async {}

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> seekRelative(Duration offset) async {}

  @override
  Future<void> setSpeed(double speed) async {}

  @override
  Future<void> togglePlayPause() async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}

class _FakeAudioRecorderService implements AudioRecorderService {
  @override
  Stream<double> get amplitudeStream => const Stream.empty();

  @override
  Stream<int> get durationMsStream => const Stream.empty();

  @override
  bool get isRecording => false;

  @override
  bool get isPaused => false;

  @override
  String? get currentFilePath => null;

  @override
  int get currentDurationMs => 0;

  @override
  Future<bool> hasPermission({bool request = true}) async => true;

  @override
  Future<Directory> recordingsDirectory() async => Directory.systemTemp;

  @override
  Future<String> createMeetingRecordingPath({String extension = 'm4a'}) async =>
      'mock.$extension';

  @override
  Future<String> createTempUtterancePath({String extension = 'm4a'}) async =>
      'chunk.$extension';

  @override
  Future<String> startMeetingRecording() async => 'mock.m4a';

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<RecordedAudioResult?> stopMeetingRecording() async => null;

  @override
  Future<void> cancelMeetingRecording() async {}

  @override
  Future<String> startUtteranceCapture({
    void Function(double dbfs, double normalized)? onAmplitude,
  }) async =>
      'chunk.m4a';

  @override
  Future<void> startPcmStream({
    required void Function(Uint8List pcmBytes) onData,
    void Function(double dbfs, double normalized)? onAmplitude,
  }) async {}

  @override
  Future<void> stopPcmStream() async {}

  @override
  Future<String?> stopUtteranceCapture() async => null;

  @override
  Future<void> cancelUtteranceCapture() async {}

  @override
  Future<String> copyImportedAudio(String sourcePath) async => sourcePath;

  @override
  Future<void> dispose() async {}
}

class _FakeTtsService implements TtsService {
  @override
  Future<void> speak(String text, String languageCode) async {}

  @override
  Future<void> stop() async {}
}

class _FakeNotificationService implements NotificationService {
  @override
  Future<void> init() async {}

  @override
  Future<bool> requestPermissions() async => true;

  @override
  Future<void> scheduleActionItemReminder({
    required ActionItem item,
    required String meetingTitle,
    required DateTime scheduledAt,
  }) async {}

  @override
  Future<void> cancelActionItemReminder(String actionItemId) async {}
}

class _FakeLiveWebsocketService implements GeminiLiveWebsocketService {
  @override
  Stream<LiveWebSocketEvent> get events => const Stream.empty();

  @override
  bool get isConnected => false;

  @override
  Future<void> connect({
    required String apiKey,
    required LanguagePair languagePair,
    required JapanesePoliteness politeness,
    required bool includeReading,
    List<String> glossary = const [],
    List<String> models = const [],
    Duration connectTimeout = const Duration(seconds: 5),
  }) async {}

  @override
  void sendPcmAudioChunk(Uint8List pcmBytes) {}

  @override
  Future<void> disconnect() async {}

  @override
  Future<void> dispose() async {}
}

class _FakeMeetingRepository implements MeetingRepository {
  _FakeMeetingRepository() {
    _meetings['m_smoke'] = Meeting(
      id: 'm_smoke',
      title: 'Họp Weekly Việt – Nhật – Anh',
      createdAt: DateTime(2026, 12, 3, 9, 0),
      durationMs: 120000,
      detectedLanguages: const ['vi', 'ja', 'en'],
      tags: const ['Công việc', 'Đối tác'],
      status: MeetingStatus.done,
      isStarred: true,
      summary: const MeetingSummary(
        overview: 'Thống nhất lịch phát hành ứng dụng tuần tới.',
        keyPoints: ['Hoàn thành UI', 'Test đa ngôn ngữ'],
        decisions: ['Chốt bản MVP'],
        openQuestions: ['Kiểm tra pin khi chạy nền'],
      ),
    );
    _segments['m_smoke'] = [
      const TranscriptSegment(
        id: 's1',
        meetingId: 'm_smoke',
        seq: 0,
        speakerLabel: 'Tanaka-san',
        startMs: 0,
        endMs: 5000,
        languageCode: 'ja',
        originalText: '本日はよろしくお願いいたします。',
        reading: 'ほんじつはよろしくおねがいいたします。',
        viText: 'Hôm nay rất mong được hợp tác cùng mọi người.',
      ),
    ];
    _actionItems['m_smoke'] = [
      const ActionItem(
        id: 'a1',
        meetingId: 'm_smoke',
        assignee: 'Tanaka-san',
        task: 'Xác nhận nghiệm thu',
        dueDate: '2026-12-10',
      ),
    ];
  }

  final Map<String, Meeting> _meetings = {};
  final Map<String, List<TranscriptSegment>> _segments = {};
  final Map<String, List<ActionItem>> _actionItems = {};
  final Map<String, List<MeetingBookmark>> _bookmarks = {};
  final Map<String, List<MeetingChatMessage>> _chats = {};

  @override
  Future<List<Meeting>> getMeetings({
    String? query,
    String? tag,
    bool starredOnly = false,
    MeetingStatus? status,
  }) async {
    return _meetings.values.where((m) {
      if (starredOnly && !m.isStarred) return false;
      if (tag != null && !m.tags.contains(tag)) return false;
      if (query != null && query.trim().isNotEmpty) {
        final q = query.toLowerCase();
        return m.title.toLowerCase().contains(q);
      }
      return true;
    }).toList();
  }

  @override
  Future<Meeting?> getMeetingById(String id) async => _meetings[id];

  @override
  Future<void> createMeeting(
    Meeting meeting, {
    List<MeetingBookmark> bookmarks = const [],
    List<TranscriptSegment> segments = const [],
    List<ActionItem> actionItems = const [],
  }) async {
    _meetings[meeting.id] = meeting;
    _bookmarks[meeting.id] = List.of(bookmarks);
    _segments[meeting.id] = List.of(segments);
    _actionItems[meeting.id] = List.of(actionItems);
  }

  @override
  Future<void> updateMeeting(Meeting meeting) async {
    _meetings[meeting.id] = meeting;
  }

  @override
  Future<void> updateMeetingStatus(
    String id,
    MeetingStatus status, {
    String? errorMessage,
  }) async {
    final existing = _meetings[id];
    if (existing != null) {
      _meetings[id] = existing.copyWith(
        status: status,
        errorMessage: errorMessage,
      );
    }
  }

  @override
  Future<void> updateMeetingTitle(String id, String title) async {
    final existing = _meetings[id];
    if (existing != null) {
      _meetings[id] = existing.copyWith(title: title);
    }
  }

  @override
  Future<void> updateMeetingTags(String id, List<String> tags) async {
    final existing = _meetings[id];
    if (existing != null) {
      _meetings[id] = existing.copyWith(tags: tags);
    }
  }

  @override
  Future<bool> toggleStar(String id) async {
    final existing = _meetings[id];
    if (existing == null) return false;
    final next = !existing.isStarred;
    _meetings[id] = existing.copyWith(isStarred: next);
    return next;
  }

  @override
  Future<void> saveAnalysisResult(
    String meetingId,
    MeetingAnalysisResult result, {
    bool preserveExistingSegments = false,
  }) async {
    final existing = _meetings[meetingId];
    if (existing != null) {
      _meetings[meetingId] = existing.copyWith(
        title: result.suggestedTitle,
        detectedLanguages: result.detectedLanguages,
        summary: result.summary,
        status: MeetingStatus.done,
      );
    }
    if (!preserveExistingSegments && result.segments.isNotEmpty) {
      _segments[meetingId] = List.of(result.segments);
    }
    _actionItems[meetingId] = List.of(result.actionItems);
  }

  @override
  Future<List<TranscriptSegment>> getSegments(String meetingId) async =>
      _segments[meetingId] ?? const [];

  @override
  Future<void> renameSpeaker(
    String meetingId, {
    required String oldSpeakerLabel,
    required String newSpeakerLabel,
  }) async {
    final list = _segments[meetingId];
    if (list != null) {
      _segments[meetingId] = list
          .map(
            (s) => s.speakerLabel == oldSpeakerLabel
                ? s.copyWith(speakerLabel: newSpeakerLabel)
                : s,
          )
          .toList();
    }
  }

  @override
  Future<List<ActionItem>> getActionItems(String meetingId) async =>
      _actionItems[meetingId] ?? const [];

  @override
  Future<bool> toggleActionItem(String actionItemId) async {
    for (final entry in _actionItems.entries) {
      for (var i = 0; i < entry.value.length; i++) {
        if (entry.value[i].id == actionItemId) {
          final next = !entry.value[i].isCompleted;
          entry.value[i] = entry.value[i].copyWith(
            isCompleted: next,
            clearReminderAt: next,
          );
          return next;
        }
      }
    }
    return false;
  }

  @override
  Future<void> updateActionItemReminder(
    String actionItemId,
    DateTime? reminderAt,
  ) async {
    for (final entry in _actionItems.entries) {
      for (var i = 0; i < entry.value.length; i++) {
        if (entry.value[i].id == actionItemId) {
          entry.value[i] = entry.value[i].copyWith(
            reminderAt: reminderAt,
            clearReminderAt: reminderAt == null,
          );
        }
      }
    }
  }

  @override
  Future<Map<String, List<Map<String, dynamic>>>> exportRawDatabaseTables() async =>
      {
        'meetings': _meetings.values.map((m) => m.toMap()).toList(),
        'transcript_segments':
            _segments.values.expand((e) => e).map((s) => s.toMap()).toList(),
        'action_items':
            _actionItems.values.expand((e) => e).map((a) => a.toMap()).toList(),
        'meeting_bookmarks':
            _bookmarks.values.expand((e) => e).map((b) => b.toMap()).toList(),
        'meeting_chats':
            _chats.values.expand((e) => e).map((c) => c.toMap()).toList(),
      };

  @override
  Future<void> mergeBackupTables({
    required List<Map<String, dynamic>> meetings,
    required List<Map<String, dynamic>> segments,
    required List<Map<String, dynamic>> actionItems,
    required List<Map<String, dynamic>> bookmarks,
    required List<Map<String, dynamic>> chats,
  }) async {}

  @override
  Future<void> addBookmark(MeetingBookmark bookmark) async {
    _bookmarks.putIfAbsent(bookmark.meetingId, () => []).add(bookmark);
  }

  @override
  Future<List<MeetingBookmark>> getBookmarks(String meetingId) async =>
      _bookmarks[meetingId] ?? const [];

  @override
  Future<List<MeetingChatMessage>> getChatMessages(String meetingId) async =>
      _chats[meetingId] ?? const [];

  @override
  Future<void> addChatMessage(MeetingChatMessage message) async {
    _chats.putIfAbsent(message.meetingId, () => []).add(message);
  }

  @override
  Future<void> clearChatMessages(String meetingId) async {
    _chats.remove(meetingId);
  }

  @override
  Future<void> deleteMeeting(
    String id, {
    bool deleteAudioFile = true,
  }) async {
    _meetings.remove(id);
    _segments.remove(id);
    _actionItems.remove(id);
    _bookmarks.remove(id);
    _chats.remove(id);
  }
}

void main() {
  late _FakeMeetingRepository fakeRepo;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fakeRepo = _FakeMeetingRepository();
  });

  Widget buildTestApp({String initialLocation = '/library'}) {
    return ProviderScope(
      overrides: [
        meetingRepositoryProvider.overrideWithValue(fakeRepo),
        audioPlayerServiceProvider.overrideWithValue(_FakeAudioPlayerService()),
        audioRecorderServiceProvider.overrideWithValue(
          _FakeAudioRecorderService(),
        ),
        ttsServiceProvider.overrideWithValue(_FakeTtsService()),
        notificationServiceProvider.overrideWithValue(
          _FakeNotificationService(),
        ),
        geminiLiveWebsocketServiceProvider.overrideWithValue(
          _FakeLiveWebsocketService(),
        ),
      ],
      child: VoiceMinutesApp(initialLocation: initialLocation),
    );
  }

  testWidgets('Main navigation tabs render cleanly without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    // Tab 1: Thư viện
    expect(find.text('Thư viện cuộc họp'), findsOneWidget);
    expect(find.text('Họp Weekly Việt – Nhật – Anh'), findsOneWidget);
    expect(find.text('VI'), findsOneWidget);
    expect(find.text('JA'), findsOneWidget);
    expect(find.text('EN'), findsOneWidget);

    // Chuyển sang Tab 2: Ghi âm
    await tester.tap(find.text('Ghi âm'));
    await tester.pumpAndSettle();
    expect(find.text('Ghi âm cuộc họp'), findsOneWidget);
    expect(find.text('Chạm để bắt đầu ghi âm'), findsOneWidget);

    // Chuyển sang Tab 3: Nghe dịch
    await tester.tap(find.text('Nghe dịch'));
    await tester.pumpAndSettle();
    expect(find.text('Nghe dịch trực tiếp'), findsOneWidget);
    expect(find.text('Hội thoại 2 chiều'), findsOneWidget);
    expect(find.text('Phụ đề trực tiếp'), findsOneWidget);
    await tester.tap(find.text('Phụ đề trực tiếp'));
    await tester.pumpAndSettle();
    expect(find.text('Live WebSocket'), findsOneWidget);
    expect(find.text('VAD REST'), findsOneWidget);

    // Chuyển sang Tab 4: Cài đặt
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    expect(find.text('Cài đặt'), findsWidgets);
    expect(find.text('Kiểm tra kết nối API'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Sao lưu & Khôi phục dữ liệu'),
      250,
      scrollable: find
          .descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Sao lưu & Khôi phục dữ liệu'), findsOneWidget);
    expect(find.text('Xuất sao lưu (Drive / File)'), findsOneWidget);
  });

  testWidgets('Meeting detail screen renders Summary, Transcript, Ask AI tabs',
      (tester) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(buildTestApp(initialLocation: '/meeting/m_smoke'));
    await tester.pumpAndSettle();

    expect(find.text('Họp Weekly Việt – Nhật – Anh'), findsOneWidget);
    expect(find.text('1. Tóm tắt nhanh'), findsOneWidget);

    await tester.ensureVisible(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(find.text('Xác nhận nghiệm thu'), findsOneWidget);
    expect(find.byIcon(Icons.notifications_none_rounded), findsOneWidget);

    // Tick action item
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    final updatedItems = await fakeRepo.getActionItems('m_smoke');
    expect(updatedItems.single.isCompleted, isTrue);

    // Tab Transcript
    await tester.tap(find.text('Transcript'));
    await tester.pumpAndSettle();
    expect(find.text('本日はよろしくお願いいたします。'), findsOneWidget);
    expect(find.text('ほんじつはよろしくおねがいいたします。'), findsOneWidget);

    // Tab Hỏi AI
    await tester.tap(find.text('Hỏi AI'));
    await tester.pumpAndSettle();
    expect(find.text('Hỏi đáp AI về cuộc họp này'), findsOneWidget);
  });
}
