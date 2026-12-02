import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:jpack_core/jpack_core.dart' show Question;

import '../data/audio/audio_player_service.dart';
import '../data/commute/commute_player.dart';
import '../data/content/content_repository.dart';
import '../data/content/study_models.dart';
import '../data/content_db/content_database.dart';
import '../data/drive/drive_api.dart';
import '../data/drive/drive_auth.dart';
import '../data/drive/drive_pack_source.dart';
import '../data/packs/local_file_pack_source.dart';
import '../data/packs/pack_source.dart';
import '../data/progress_db/progress_database.dart';
import '../data/settings/settings_repository.dart';
import '../data/srs/srs_repository.dart';
import 'app_env.dart';
import 'm11_providers.dart' show commutePlayerProvider;
import 'm6_providers.dart' show habitServiceProvider;

/// Phụ thuộc cấp app; `main()` và test override bằng `overrideWithValue`.
final appEnvProvider = Provider<AppEnv>((ref) => throw UnimplementedError('appEnvProvider chưa được override'));

/// Tăng mỗi lần `progress.db` bị thay (khôi phục sao lưu) để mọi provider phụ thuộc dựng lại.
class ProgressEpoch extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final progressEpochProvider = NotifierProvider<ProgressEpoch, int>(ProgressEpoch.new);

/// `ProgressDatabase` hiện hành. Luôn đọc qua provider này (không giữ tham chiếu lâu dài tới `env.progress`).
final progressDbProvider = Provider<ProgressDatabase>((ref) {
  ref.watch(progressEpochProvider);
  return ref.watch(appEnvProvider).progress;
});

final installedPacksProvider = StreamProvider<List<PackRow>>(
  (ref) => ref.watch(appEnvProvider).packRepository.watchInstalled(),
);

// ------------------------------------------------------------------ Cài đặt
class SettingsController extends Notifier<AppSettingsData> {
  @override
  AppSettingsData build() => ref.read(appEnvProvider).initialSettings;

  SettingsRepository get _repo => ref.read(appEnvProvider).settingsRepository;

  Future<void> setShowFurigana(bool v) async {
    state = state.copyWith(showFurigana: v);
    await _repo.setShowFurigana(v);
  }

  Future<void> setAutoPlayAudio(bool v) async {
    state = state.copyWith(autoPlayAudio: v);
    await _repo.setAutoPlayAudio(v);
  }

  Future<void> setThemeMode(ThemeMode m) async {
    state = state.copyWith(themeMode: m);
    await _repo.setThemeMode(m);
  }

  Future<void> setDailyNewCards(int v) async {
    state = state.copyWith(dailyNewCards: clampDailyNewCards(v));
    await _repo.setDailyNewCards(v);
  }

  Future<void> setTargetRetention(double v) async {
    state = state.copyWith(targetRetention: clampRetention(v));
    await _repo.setTargetRetention(v);
  }

  Future<void> setDailyCardGoal(int v) async {
    state = state.copyWith(dailyCardGoal: snapToChoice(v, dailyCardGoalChoices, defaultDailyCardGoal));
    // Qua HabitService để ghi cả lịch sử mục tiêu (đổi mục tiêu không làm đứt chuỗi cũ).
    await ref.read(habitServiceProvider).setGoal(v);
  }

  Future<void> setSoundEnabled(bool v) async {
    state = state.copyWith(soundEnabled: v);
    await _repo.setSoundEnabled(v);
  }

  Future<void> setHapticEnabled(bool v) async {
    state = state.copyWith(hapticEnabled: v);
    await _repo.setHapticEnabled(v);
  }

  Future<void> setSessionChunkSize(int v) async {
    state = state.copyWith(sessionChunkSize: snapToChoice(v, sessionChunkChoices, defaultSessionChunkSize));
    await _repo.setSessionChunkSize(v);
  }

  Future<void> setReviewModesEnabled(bool v) async {
    state = state.copyWith(reviewModesEnabled: v);
    await _repo.setReviewModesEnabled(v);
  }

  Future<void> setTypingModeEnabled(bool v) async {
    state = state.copyWith(typingModeEnabled: v);
    await _repo.setTypingModeEnabled(v);
  }

  Future<void> setChatModel(String id) async {
    final v = id.trim();
    if (!isValidChatModel(v)) return;
    state = state.copyWith(chatModel: v);
    await _repo.setChatModel(v);
  }

  Future<void> setChatSendContext(bool v) async {
    state = state.copyWith(chatSendContext: v);
    await _repo.setChatSendContext(v);
  }

  Future<void> setDriveFolderId(String id) async {
    state = state.copyWith(driveFolderId: id);
    await _repo.setDriveFolderId(id);
  }

  Future<void> setGoogleServerClientId(String id) async {
    state = state.copyWith(googleServerClientId: id);
    await _repo.setGoogleServerClientId(id);
  }
}

final settingsProvider = NotifierProvider<SettingsController, AppSettingsData>(SettingsController.new);

// ------------------------------------------------------------------ Nguồn gói
final localPackSourceProvider = Provider<PackSource>((ref) => LocalFilePackSource());

final httpClientProvider = Provider<http.Client>((ref) {
  final c = http.Client();
  ref.onDispose(c.close);
  return c;
});

final driveAuthProvider = Provider<DriveAuth>(
  (ref) => GoogleDriveAuth(
    serverClientId: () {
      final fromApp = ref.read(settingsProvider).googleServerClientId.trim();
      return fromApp.isEmpty ? defaultServerClientId : fromApp;
    },
  ),
);

final driveApiProvider = Provider<DriveApi>(
  (ref) =>
      DriveApi(client: ref.watch(httpClientProvider), tokenProvider: () => ref.read(driveAuthProvider).accessToken()),
);

final drivePackSourceProvider = Provider<PackSource>(
  (ref) => DrivePackSource(
    api: ref.watch(driveApiProvider),
    folderId: () => ref.read(settingsProvider).driveFolderId,
    cacheDir: ref.watch(appEnvProvider).storage.cacheDir,
  ),
);

// ------------------------------------------------------------------ Học (M2)
final contentRepositoryProvider = Provider<ContentRepository>(
  (ref) => ContentRepository(ref.watch(appEnvProvider).content),
);

final srsRepositoryProvider = Provider<SrsRepository>((ref) {
  final env = ref.watch(appEnvProvider);
  return SrsRepository(progress: ref.watch(progressDbProvider), clock: env.clock);
});

/// Tập `item_uid` đã có thẻ ôn tập (để hiện "Đã trong ôn tập").
final srsCardUidsProvider = StreamProvider<Set<String>>((ref) => ref.watch(srsRepositoryProvider).watchCardUids());

/// Bản thật dùng just_audio; test override bằng bản giả.
final audioPlayerServiceProvider = Provider<AudioPlayerService>((ref) {
  final s = JustAudioPlayerService();
  ref.onDispose(s.dispose);
  return s;
});

final packAudioPlayerProvider = Provider<PackAudioPlayer>(
  (ref) => PackAudioPlayer(
    storage: ref.watch(appEnvProvider).storage,
    service: ref.watch(audioPlayerServiceProvider),
    // Phát audio gói thì dừng Nghe rảnh tay (một nguồn tiếng tại một thời điểm).
    onBeforePlay: () => ref.read(commutePlayerProvider).stopIfActive().ignore(),
  ),
);

/// Bộ lọc danh sách bài (gói / cấp JLPT).
class LessonFilterController extends Notifier<LessonFilter> {
  @override
  LessonFilter build() => const LessonFilter();

  void setPack(String? packId) => state = LessonFilter(packId: packId, jlptLevel: state.jlptLevel);
  void setLevel(String? level) => state = LessonFilter(packId: state.packId, jlptLevel: level);
}

final lessonFilterProvider = NotifierProvider<LessonFilterController, LessonFilter>(LessonFilterController.new);

// Các provider dưới đây phụ thuộc installedPacksProvider để tự làm mới khi bật/tắt/xoá gói.
final lessonListProvider = FutureProvider.autoDispose<List<LessonSummary>>((ref) {
  ref.watch(installedPacksProvider);
  return ref.watch(contentRepositoryProvider).lessons(filter: ref.watch(lessonFilterProvider));
});

final lessonContentProvider = FutureProvider.autoDispose.family<LessonContent?, String>((ref, uid) {
  ref.watch(installedPacksProvider);
  return ref.watch(contentRepositoryProvider).lessonContent(uid);
});

final vocabProvider = FutureProvider.autoDispose.family<VocabItem?, String>((ref, uid) {
  ref.watch(installedPacksProvider);
  return ref.watch(contentRepositoryProvider).vocab(uid);
});

final kanjiProvider = FutureProvider.autoDispose.family<KanjiItem?, String>((ref, uid) {
  ref.watch(installedPacksProvider);
  return ref.watch(contentRepositoryProvider).kanji(uid);
});

final grammarProvider = FutureProvider.autoDispose.family<GrammarItem?, String>((ref, uid) {
  ref.watch(installedPacksProvider);
  return ref.watch(contentRepositoryProvider).grammar(uid);
});

/// Bài tập theo phạm vi: `grammar:<uid>` hoặc `lesson:<uid>`.
final exercisesProvider = FutureProvider.autoDispose.family<List<Question>, String>((ref, scope) {
  final repo = ref.watch(contentRepositoryProvider);
  final i = scope.indexOf(':');
  final uid = scope.substring(i + 1);
  return scope.substring(0, i) == 'grammar' ? repo.exercisesForGrammar(uid) : repo.exercisesForLesson(uid);
});
