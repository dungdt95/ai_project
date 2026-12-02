import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/achievements/achievement_service.dart';
import '../data/commute/audio_service_commute_player.dart';
import '../data/commute/commute_models.dart';
import '../data/commute/commute_player.dart';
import '../data/commute/commute_playlist_builder.dart';
import '../data/commute/commute_repository.dart';
import '../data/content/study_models.dart';
import 'exam_providers.dart';
import 'm6_providers.dart';
import 'm9_providers.dart';
import 'providers.dart';
import 'study_providers.dart';

// Provider của M11: Nghe rảnh tay và Huy hiệu.

/// Bản thật (phát nền + thông báo media). Test override bằng bản giả. Sống suốt vòng đời app: dịch vụ nền
/// `audio_service` chỉ khởi tạo được một lần.
final commutePlayerProvider = Provider<CommutePlayer>((ref) {
  final p = AudioServiceCommutePlayer(clock: ref.watch(appEnvProvider).clock);
  ref.onDispose(p.dispose);
  return p;
});

final commuteStateProvider = StreamProvider<CommuteState>((ref) async* {
  final p = ref.watch(commutePlayerProvider);
  yield p.state;
  yield* p.states;
});

final commuteRepositoryProvider = Provider<CommuteRepository>(
  (ref) => CommuteRepository(
    progress: ref.watch(progressDbProvider),
    content: ref.watch(contentRepositoryProvider),
    mistakes: ref.watch(mistakeRepositoryProvider),
    clock: ref.watch(appEnvProvider).clock,
  ),
);

/// Bài học của các gói đang bật (để chọn nguồn "Một bài học").
final commuteLessonsProvider = FutureProvider.autoDispose<List<LessonSummary>>((ref) {
  ref.watch(installedPacksProvider);
  return ref.watch(contentRepositoryProvider).lessons();
});

/// Dựng playlist: lấy mục theo nguồn rồi kiểm file audio tồn tại thật trong gói. Test override được.
final commutePlaylistLoaderProvider = Provider<Future<CommutePlaylist> Function(CommuteSource, {String? lessonUid})>((
  ref,
) {
  final repo = ref.watch(commuteRepositoryProvider);
  final audio = ref.watch(packAudioPlayerProvider);
  return (source, {lessonUid}) async => buildCommutePlaylist(
    await repo.items(source, lessonUid: lessonUid),
    resolve: (dir, r) => r != null && audio.exists(dir, r) ? audio.resolve(dir, r) : null,
  );
});

// ------------------------------------------------------------------ Huy hiệu
final achievementServiceProvider = Provider<AchievementService>((ref) {
  final progress = ref.watch(progressDbProvider);
  return AchievementService(
    progress: progress,
    clock: ref.watch(appEnvProvider).clock,
    stats: DbAchievementStatsSource(
      progress: progress,
      habit: ref.watch(habitServiceProvider),
      activity: ref.watch(activityRepositoryProvider),
      kanjiSummaries: () async => (await ref.read(kanjiWallRepositoryProvider).summaryByPack()).values,
      examGroups: () async => {
        for (final e in await ref.read(examContentRepositoryProvider).exams()) e.uid: e.exam.scoreGroups,
      },
    ),
  );
});

final achievementStatusesProvider = FutureProvider.autoDispose<List<AchievementStatus>>((ref) {
  ref.watch(installedPacksProvider);
  return ref.watch(achievementServiceProvider).statuses();
});
