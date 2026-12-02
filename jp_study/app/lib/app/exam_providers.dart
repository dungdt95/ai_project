import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/wakelock_service.dart';
import '../data/audio/exam_audio_player.dart';
import '../data/exam/exam_content_repository.dart';
import '../data/exam/exam_data.dart';
import '../data/exam/exam_review_service.dart';
import '../data/exam/exam_session_repository.dart';
import '../data/progress_db/progress_database.dart';
import 'providers.dart';
import 'study_providers.dart';

// Provider của M4: phòng thi JLPT offline.

final examContentRepositoryProvider = Provider<ExamContentRepository>(
  (ref) => ExamContentRepository(ref.watch(appEnvProvider).content, ref.watch(contentRepositoryProvider)),
);

final examSessionRepositoryProvider = Provider<ExamSessionRepository>((ref) {
  final env = ref.watch(appEnvProvider);
  return ExamSessionRepository(progress: ref.watch(progressDbProvider), clock: env.clock);
});

final examReviewServiceProvider = Provider<ExamReviewService>(
  (ref) => ExamReviewService(
    mistakes: ref.watch(mistakeRepositoryProvider),
    content: ref.watch(contentRepositoryProvider),
    srs: ref.watch(srsRepositoryProvider),
  ),
);

/// Bản thật dùng `wakelock_plus`; test override bằng bản giả.
final wakelockServiceProvider = Provider<WakelockService>((ref) => const WakelockPlusService());

/// Nhà máy tạo trình phát audio cho mỗi lượt vào phòng thi (phòng thi tự dispose); test override bằng bản giả.
final examAudioPlayerFactoryProvider = Provider<ExamAudioPlayer Function()>((ref) => JustAudioExamPlayer.new);

/// Cấp JLPT đang lọc ở danh sách đề (`null` = tất cả).
class ExamLevelController extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? level) => state = level;
}

final examLevelProvider = NotifierProvider<ExamLevelController, String?>(ExamLevelController.new);

final examEntriesProvider = FutureProvider.autoDispose<List<ExamEntry>>((ref) {
  ref.watch(installedPacksProvider);
  return ref.watch(examContentRepositoryProvider).exams(level: ref.watch(examLevelProvider));
});

final examStatsProvider = StreamProvider.autoDispose<Map<String, ExamStats>>(
  (ref) => ref.watch(examSessionRepositoryProvider).watchStats(),
);

/// Phiên `in_progress` của từng đề.
final examInProgressProvider = StreamProvider.autoDispose<Map<String, ExamSessionRow>>(
  (ref) => ref.watch(examSessionRepositoryProvider).watchInProgress(),
);

final examDataProvider = FutureProvider.autoDispose.family<ExamData?, String>((ref, uid) {
  ref.watch(installedPacksProvider);
  return ref.watch(examContentRepositoryProvider).examData(uid);
});

final examAttemptsProvider = FutureProvider.autoDispose.family<List<ExamAttemptRow>, String>((ref, uid) {
  ref.watch(examStatsProvider); // làm mới khi có lần thi mới
  return ref.watch(examSessionRepositoryProvider).attempts(uid);
});

final examAttemptProvider = FutureProvider.autoDispose.family<ExamAttemptRow?, int>(
  (ref, id) => ref.watch(examSessionRepositoryProvider).attempt(id),
);
