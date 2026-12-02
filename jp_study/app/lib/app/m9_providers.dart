import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jpack_core/jpack_core.dart' show Question;

import '../data/exam/personal_best.dart';
import '../data/games/activity_repository.dart';
import '../data/games/boss.dart';
import '../data/games/conj_question.dart';
import '../data/games/game_content_repository.dart';
import '../data/games/kanji_wall.dart';
import '../data/games/kanji_wall_repository.dart';
import '../data/games/speed_match.dart';
import 'exam_providers.dart';
import 'm6_providers.dart';
import 'providers.dart';

// Provider của M9: trò chơi tiến bộ (Bức tường Kanji, Ghép 60 s, Chia thể 60 s, Boss) và Personal Best.

/// Nguồn ngẫu nhiên của các trò chơi; test override bằng `Random(seed)` để lặp lại được (DEV_RULES §8.6).
final gameRandomProvider = Provider<Random>((ref) => Random());

final gameContentRepositoryProvider = Provider<GameContentRepository>(
  (ref) => GameContentRepository(ref.watch(appEnvProvider).content),
);

final activityRepositoryProvider = Provider<ActivityRepository>(
  (ref) => ActivityRepository(progress: ref.watch(progressDbProvider), clock: ref.watch(appEnvProvider).clock),
);

final kanjiWallRepositoryProvider = Provider<KanjiWallRepository>(
  (ref) =>
      KanjiWallRepository(content: ref.watch(gameContentRepositoryProvider), progress: ref.watch(progressDbProvider)),
);

/// Kỷ lục (điểm cao nhất) của một trò chơi theo phạm vi; `null` khi chưa chơi.
typedef BestKey = ({String kind, String scope});

final gameBestProvider = FutureProvider.autoDispose.family<int?, BestKey>(
  (ref, k) => ref.watch(activityRepositoryProvider).bestScore(k.kind, scopeKey: k.scope),
);

/// Ô Kanji của một gói (`null` = mọi gói đang bật).
final kanjiWallEntriesProvider = FutureProvider.autoDispose.family<List<KanjiWallEntry>, String?>((ref, packId) {
  ref.watch(installedPacksProvider);
  return ref.watch(kanjiWallRepositoryProvider).entries(packId: packId);
});

/// "Kanji: x/y chữ đã nhớ" theo gói (Home). Tính lại sau mỗi phiên ôn (qua `habitSnapshotProvider` bị invalidate).
final kanjiWallSummaryProvider = FutureProvider.autoDispose<Map<String, KanjiWallSummary>>((ref) {
  ref.watch(installedPacksProvider);
  ref.watch(srsCardUidsProvider);
  ref.watch(habitSnapshotProvider);
  return ref.watch(kanjiWallRepositoryProvider).summaryByPack();
});

final speedMatchPoolProvider = FutureProvider.autoDispose.family<List<MatchCard>, String?>((ref, packId) {
  ref.watch(installedPacksProvider);
  return ref.watch(kanjiWallRepositoryProvider).matchPool(packId: packId);
});

final conjWordsProvider = FutureProvider.autoDispose.family<List<ConjWord>, String?>((ref, packId) {
  ref.watch(installedPacksProvider);
  return ref.watch(gameContentRepositoryProvider).conjWords(packId: packId);
});

// ------------------------------------------------------------------ Boss
typedef BossKey = ({String packId, int index});

/// Trạng thái một Boss trong danh sách bài.
class BossStatus {
  const BossStatus({required this.cluster, required this.progress, required this.conquered});

  final BossCluster cluster;
  final BossProgress progress;

  /// Đã từng đạt ≥ 80% trong một lượt.
  final bool conquered;
}

/// Mọi cụm Boss của các gói đang bật: `scope_key -> trạng thái`. Làm mới bằng `invalidate` sau mỗi lượt Boss.
final bossStatusesProvider = FutureProvider.autoDispose<Map<String, BossStatus>>((ref) async {
  ref.watch(installedPacksProvider);
  final srs = ref.watch(srsCardUidsProvider).asData?.value ?? const <String>{};
  final byPack = await ref.watch(gameContentRepositoryProvider).lessonsByPack();
  final records = await ref.watch(activityRepositoryProvider).records(ActivityKind.boss);
  final passed = {
    for (final r in records)
      if (bossPassed(r.score, r.maxScore)) r.scopeKey,
  };
  return {
    for (final e in byPack.entries)
      for (final c in buildBossClusters(e.key, e.value))
        c.scopeKey: BossStatus(cluster: c, progress: bossProgress(c, srs), conquered: passed.contains(c.scopeKey)),
  };
});

final bossClusterProvider = FutureProvider.autoDispose.family<BossCluster?, BossKey>((ref, key) async {
  ref.watch(installedPacksProvider);
  final lessons = (await ref.watch(gameContentRepositoryProvider).lessonsByPack(packId: key.packId))[key.packId];
  if (lessons == null) return null;
  for (final c in buildBossClusters(key.packId, lessons)) {
    if (c.index == key.index) return c;
  }
  return null;
});

/// Đề 15 câu của Boss (tất định theo `scope_key`).
final bossQuestionsProvider = FutureProvider.autoDispose.family<List<Question>, BossKey>((ref, key) async {
  final cluster = await ref.watch(bossClusterProvider(key).future);
  if (cluster == null) return const [];
  final content = ref.watch(contentRepositoryProvider);
  return pickBossQuestions(
    cluster: cluster,
    quizPool: await content.quizItems(packId: key.packId),
    exercises: await content.exercisesLinkedTo(cluster.itemUids),
  );
});

// ------------------------------------------------------------------ Personal Best
/// So sánh lượt thi với lượt trước cùng đề; `null` khi đây là lượt đầu hoặc không có đề.
final personalBestProvider = FutureProvider.autoDispose.family<PersonalBest?, int>((ref, attemptId) async {
  final attempt = await ref.watch(examAttemptProvider(attemptId).future);
  if (attempt == null) return null;
  final data = await ref.watch(examDataProvider(attempt.examUid).future);
  if (data == null) return null;
  final all = await ref.watch(examAttemptsProvider(attempt.examUid).future);
  return comparePersonalBest(AttemptSnapshot.fromRow(attempt), [
    for (final a in all) AttemptSnapshot.fromRow(a),
  ], data.exam.scoreGroups);
});
