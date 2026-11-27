import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jpack_core/jpack_core.dart' show Question;

import '../data/grammar/grammar_drill_ref.dart';
import '../data/mistakes/mistake_question_resolver.dart';
import '../data/mistakes/mistake_repository.dart';
import '../data/progress_db/progress_database.dart';
import '../data/srs/fsrs_scheduler.dart';
import '../data/srs/review_service.dart';
import '../data/srs/srs_scheduler.dart';
import 'providers.dart';

// Provider của M3: ôn tập SRS, Quick Quiz, Sổ lỗi sai.

/// Bản FSRS với `target_retention` lấy từ Cài đặt; test override bằng bản khác.
final srsSchedulerProvider = Provider<SrsScheduler>(
  (ref) => FsrsScheduler(targetRetention: ref.watch(settingsProvider.select((s) => s.targetRetention))),
);

final reviewServiceProvider = Provider<ReviewService>((ref) {
  final env = ref.watch(appEnvProvider);
  return ReviewService(
    progress: ref.watch(progressDbProvider),
    content: ref.watch(contentRepositoryProvider),
    clock: env.clock,
    scheduler: ref.watch(srsSchedulerProvider),
    dailyNewCards: ref.watch(settingsProvider.select((s) => s.dailyNewCards)),
  );
});

/// Hàng đợi ôn hôm nay theo bộ lọc loại; tự làm mới khi thẻ/gói/cài đặt đổi.
final reviewQueueProvider = FutureProvider.autoDispose.family<ReviewQueue, ReviewTypeFilter>((ref, filter) {
  ref.watch(srsCardUidsProvider);
  ref.watch(installedPacksProvider);
  return ref.watch(reviewServiceProvider).buildQueue(filter: filter);
});

final mistakeRepositoryProvider = Provider<MistakeRepository>((ref) {
  final env = ref.watch(appEnvProvider);
  return MistakeRepository(
    progress: ref.watch(progressDbProvider),
    clock: env.clock,
    content: ref.watch(contentRepositoryProvider),
    srs: ref.watch(srsRepositoryProvider),
  );
});

final unresolvedMistakeCountProvider = StreamProvider<int>(
  (ref) => ref.watch(mistakeRepositoryProvider).watchUnresolvedCount(),
);

final mistakeResolverProvider = Provider<MistakeQuestionResolver>(
  (ref) => MistakeQuestionResolver(ref.watch(contentRepositoryProvider)),
);

/// Một dòng Sổ lỗi sai kèm câu dựng lại (`question` và `drill` đều `null` = nội dung không còn).
/// Câu `drill:*` (M10) dựng thành [drill], các loại khác thành [question].
class MistakeEntry {
  const MistakeEntry({required this.row, required this.question, this.drill});

  final MistakeRow row;
  final Question? question;
  final GrammarDrillRef? drill;

  /// Làm lại được (còn nội dung).
  bool get playable => question != null || drill != null;
}

final mistakeEntriesProvider = FutureProvider.autoDispose<List<MistakeEntry>>((ref) async {
  ref.watch(installedPacksProvider);
  ref.watch(unresolvedMistakeCountProvider);
  final rows = await ref.watch(mistakeRepositoryProvider).unresolved();
  final resolver = ref.watch(mistakeResolverProvider);
  return [
    for (final r in rows)
      MistakeEntry(row: r, question: await resolver.resolve(r), drill: await resolver.resolveDrill(r)),
  ];
});
