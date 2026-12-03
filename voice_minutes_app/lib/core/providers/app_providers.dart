import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/app_settings.dart';
import '../../models/meeting.dart';
import '../../models/meeting_status.dart';
import '../database/app_database.dart';
import '../database/meeting_repository.dart';
import '../services/audio_player_service.dart';
import '../services/audio_recorder_service.dart';
import '../services/backup_service.dart';
import '../services/export_service.dart';
import '../services/gemini_live_translate_service.dart';
import '../services/gemini_live_websocket_service.dart';
import '../services/gemini_meeting_service.dart';
import '../services/notification_service.dart';
import '../services/settings_service.dart';
import '../services/tts_service.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError(
    'appDatabaseProvider phải được override khi khởi động ứng dụng.',
  );
});

final meetingRepositoryProvider = Provider<MeetingRepository>((ref) {
  return MeetingRepository(ref.watch(appDatabaseProvider));
});

final settingsServiceProvider = Provider<SettingsService>((ref) {
  return SettingsService();
});

final settingsProvider =
    AsyncNotifierProvider<SettingsController, AppSettings>(
  SettingsController.new,
);

class SettingsController extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() async {
    return ref.read(settingsServiceProvider).load();
  }

  Future<void> reload() async {
    state = AsyncData(await ref.read(settingsServiceProvider).load());
  }

  Future<void> _update(AppSettings Function(AppSettings current) transform) async {
    final current = state.value ?? await ref.read(settingsServiceProvider).load();
    final updated = transform(current);
    state = AsyncData(updated);
    await ref.read(settingsServiceProvider).save(updated);
  }

  Future<void> setApiKey(String key) =>
      _update((s) => s.copyWith(geminiApiKey: key.trim()));

  Future<void> setDefaultLanguagePair(LanguagePair pair) =>
      _update((s) => s.copyWith(defaultLanguagePair: pair));

  Future<void> setJapanesePoliteness(JapanesePoliteness style) =>
      _update((s) => s.copyWith(japanesePoliteness: style));

  Future<void> setShowJapaneseReading(bool value) =>
      _update((s) => s.copyWith(showJapaneseReading: value));

  Future<void> setAutoPlayTts(bool value) =>
      _update((s) => s.copyWith(autoPlayTts: value));

  Future<void> setThemePreference(AppThemePreference pref) =>
      _update((s) => s.copyWith(themePreference: pref));

  Future<void> addGlossaryTerm(String term) async {
    final clean = term.trim();
    if (clean.isEmpty) return;
    await _update((s) {
      if (s.customGlossary.contains(clean)) return s;
      return s.copyWith(customGlossary: [...s.customGlossary, clean]);
    });
  }

  Future<void> removeGlossaryTerm(String term) async {
    await _update(
      (s) => s.copyWith(
        customGlossary: s.customGlossary.where((e) => e != term).toList(),
      ),
    );
  }
}

final geminiMeetingServiceProvider = Provider<GeminiMeetingService>((ref) {
  return GeminiMeetingService();
});

final geminiLiveTranslateServiceProvider =
    Provider<GeminiLiveTranslateService>((ref) {
  return GeminiLiveTranslateService();
});

final geminiLiveWebsocketServiceProvider =
    Provider<GeminiLiveWebsocketService>((ref) {
  final service = GeminiLiveWebsocketService();
  ref.onDispose(() {
    service.dispose();
  });
  return service;
});

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(
    repository: ref.watch(meetingRepositoryProvider),
    settingsService: ref.watch(settingsServiceProvider),
  );
});

final audioRecorderServiceProvider = Provider<AudioRecorderService>((ref) {
  final service = AudioRecorderService();
  ref.onDispose(() {
    service.dispose();
  });
  return service;
});

final audioPlayerServiceProvider = Provider<AudioPlayerService>((ref) {
  final service = AudioPlayerService();
  ref.onDispose(() {
    service.dispose();
  });
  return service;
});

final ttsServiceProvider = Provider<TtsService>((ref) {
  final service = TtsService();
  ref.onDispose(() {
    service.stop();
  });
  return service;
});

final exportServiceProvider = Provider<ExportService>((ref) {
  return ExportService();
});

/// Theo dõi tiến trình phân tích AI theo từng `meetingId`.
class AnalysisProgress {
  const AnalysisProgress({
    required this.stage,
    required this.progress,
  });

  final String stage;
  final double progress;
}

class AnalysisProgressNotifier extends Notifier<Map<String, AnalysisProgress>> {
  @override
  Map<String, AnalysisProgress> build() => const {};

  void setStage(String meetingId, String stage, double progress) {
    state = {
      ...state,
      meetingId: AnalysisProgress(stage: stage, progress: progress),
    };
  }

  void clear(String meetingId) {
    if (!state.containsKey(meetingId)) return;
    final copy = Map<String, AnalysisProgress>.from(state);
    copy.remove(meetingId);
    state = copy;
  }
}

final analysisProgressProvider =
    NotifierProvider<AnalysisProgressNotifier, Map<String, AnalysisProgress>>(
  AnalysisProgressNotifier.new,
);

/// Điều phối quy trình upload & phân tích cuộc họp bằng Gemini, giữ an toàn offline.
class MeetingAnalysisCoordinator {
  MeetingAnalysisCoordinator(this._ref);

  final Ref _ref;
  final Set<String> _inFlightMeetingIds = <String>{};

  Future<bool> analyzeMeeting(
    Meeting meeting, {
    void Function()? onDataChanged,
  }) async {
    if (_inFlightMeetingIds.contains(meeting.id)) {
      return false;
    }
    _inFlightMeetingIds.add(meeting.id);

    final repo = _ref.read(meetingRepositoryProvider);
    final gemini = _ref.read(geminiMeetingServiceProvider);
    final progress = _ref.read(analysisProgressProvider.notifier);
    final settings = _ref.read(settingsProvider).value ??
        await _ref.read(settingsServiceProvider).load();

    var finished = false;
    Future<void>? pendingProcessingUpdate;

    try {
      await repo.updateMeetingStatus(meeting.id, MeetingStatus.uploading);
      progress.setStage(meeting.id, 'Đang chuẩn bị tải lên...', 0.05);
      onDataChanged?.call();

      final bookmarks = await repo.getBookmarks(meeting.id);
      var switchedToProcessing = false;

      final result = await gemini.analyzeMeetingAudio(
        apiKey: settings.geminiApiKey,
        meeting: meeting,
        bookmarks: bookmarks,
        glossary: settings.customGlossary,
        onStageProgress: (stage, pct) {
          if (finished) return;
          progress.setStage(meeting.id, stage, pct);
          if (!switchedToProcessing && pct >= 0.99) {
            switchedToProcessing = true;
            pendingProcessingUpdate = repo
                .updateMeetingStatus(meeting.id, MeetingStatus.processing)
                .then((_) {
              if (!finished) onDataChanged?.call();
            });
          }
        },
      );

      finished = true;
      await pendingProcessingUpdate;
      await repo.saveAnalysisResult(meeting.id, result);
      progress.clear(meeting.id);
      onDataChanged?.call();
      return true;
    } catch (e) {
      finished = true;
      await pendingProcessingUpdate;
      await repo.updateMeetingStatus(
        meeting.id,
        MeetingStatus.failed,
        errorMessage: e.toString(),
      );
      progress.clear(meeting.id);
      onDataChanged?.call();
      return false;
    } finally {
      _inFlightMeetingIds.remove(meeting.id);
    }
  }
}

final meetingAnalysisCoordinatorProvider =
    Provider<MeetingAnalysisCoordinator>((ref) {
  return MeetingAnalysisCoordinator(ref);
});
