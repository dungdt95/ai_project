import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/skill.dart';
import 'providers.dart';
import 'skill_repository.dart';
import 'skill_service.dart';

final skillRepositoryProvider = Provider<SkillRepository>(
  (ref) =>
      SkillRepository(ref.watch(appDatabaseProvider), ref.watch(clockProvider)),
);

/// Test override để không phụ thuộc rootBundle.
final skillAssetLoaderProvider = Provider<Future<String> Function()>(
  (ref) =>
      () => rootBundle.loadString(SkillService.assetPath),
);

final skillServiceProvider = Provider<SkillService>(
  (ref) => SkillService(
    repository: ref.watch(skillRepositoryProvider),
    prefs: ref.watch(sharedPreferencesProvider),
    loadAsset: ref.watch(skillAssetLoaderProvider),
  ),
);

/// Tăng mỗi khi tiến độ học đổi để các màn đọc tiến độ tự tải lại.
class SkillRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final skillRevisionProvider = NotifierProvider<SkillRevision, int>(
  SkillRevision.new,
);

final skillContentProvider = FutureProvider<SkillContent>(
  (ref) => ref.watch(skillServiceProvider).content(),
);

final skillProgressProvider =
    FutureProvider.autoDispose<Map<String, SkillProgress>>((ref) {
      ref.watch(skillRevisionProvider);
      return ref.watch(skillRepositoryProvider).all();
    });

/// Bài học tiếp theo (null khi đã xong hết hoặc chưa tải được).
final nextSkillProvider = FutureProvider.autoDispose<Skill?>((ref) async {
  final content = await ref.watch(skillContentProvider.future);
  final progress = await ref.watch(skillProgressProvider.future);
  return content.nextSkill(progress.keys.toSet());
});

Future<void> markSkillDone(WidgetRef ref, String skillId) async {
  await ref.read(skillRepositoryProvider).complete(skillId, SkillMethod.manual);
  ref.read(skillRevisionProvider.notifier).bump();
}

Future<void> unmarkSkill(WidgetRef ref, String skillId) async {
  await ref.read(skillRepositoryProvider).uncomplete(skillId);
  ref.read(skillRevisionProvider.notifier).bump();
}
