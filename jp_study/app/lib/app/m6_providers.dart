import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/feedback/feedback_service.dart';
import '../data/habit/habit_service.dart';
import 'providers.dart';
import 'study_providers.dart';

// Provider của M6: phản hồi âm thanh/rung, mục tiêu ngày + chuỗi, tiến độ gói.

/// Bản thật phát âm/rung theo Cài đặt; test override bằng bản giả.
final feedbackServiceProvider = Provider<FeedbackService>((ref) {
  final s = DeviceFeedbackService(
    soundEnabled: () => ref.read(settingsProvider).soundEnabled,
    hapticEnabled: () => ref.read(settingsProvider).hapticEnabled,
    sfx: JustAudioSfxPlayer(),
  );
  ref.onDispose(s.dispose);
  return s;
});

final habitServiceProvider = Provider<HabitService>((ref) {
  final env = ref.watch(appEnvProvider);
  return HabitService(progress: ref.watch(progressDbProvider), clock: env.clock);
});

/// Dùng băng cho ngày bị lỡ rồi trả ảnh chụp thói quen. Làm mới khi thẻ đổi hoặc sau phiên ôn (`invalidate`).
final habitSnapshotProvider = FutureProvider.autoDispose<HabitSnapshot>((ref) async {
  ref.watch(srsCardUidsProvider);
  ref.watch(settingsProvider.select((s) => s.dailyCardGoal));
  final svc = ref.watch(habitServiceProvider);
  await svc.reconcile();
  return svc.snapshot();
});

/// Thời gian trung vị mỗi thẻ (ms) để ước tính phút trên nút "Tiếp tục ôn".
final cardDurationProvider = FutureProvider.autoDispose<int>((ref) {
  ref.watch(srsCardUidsProvider);
  return ref.watch(reviewServiceProvider).medianCardDurationMs();
});

class PackProgress {
  const PackProgress({required this.packId, required this.name, required this.done, required this.total});

  final String packId, name;

  /// Số mục đã vào `srs_cards`.
  final int done, total;

  double get fraction => total == 0 ? 0 : done / total;
}

/// Mục đã vào SRS / tổng mục, theo từng gói đang bật.
final packProgressProvider = FutureProvider.autoDispose<List<PackProgress>>((ref) async {
  final packs = ref.watch(installedPacksProvider).asData?.value ?? const [];
  final uids = ref.watch(srsCardUidsProvider).asData?.value ?? const <String>{};
  final byPack = await ref.watch(contentRepositoryProvider).enabledPackItemUids();
  return [
    for (final p in packs)
      if (p.isEnabled && byPack[p.packId] != null)
        PackProgress(
          packId: p.packId,
          name: p.name,
          done: byPack[p.packId]!.where(uids.contains).length,
          total: byPack[p.packId]!.length,
        ),
  ];
});
