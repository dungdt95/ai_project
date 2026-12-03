import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/services/backup_file_picker.dart';
import 'backup_service.dart';
import 'journal_providers.dart';
import 'pantry_providers.dart';
import 'plan_providers.dart';
import 'providers.dart';
import 'skill_providers.dart';
import 'stats_providers.dart';

/// Test override bằng bản giả (không nạp plugin chọn file).
final backupFilePickerProvider = Provider<BackupFilePicker>(
  (ref) => const PluginBackupFilePicker(),
);

final backupServiceProvider = Provider<BackupService>(
  (ref) => BackupService(
    db: ref.watch(appDatabaseProvider),
    recipes: ref.watch(recipeRepositoryProvider),
    profile: ref.watch(profileRepositoryProvider),
    settings: ref.watch(aiSettingsStoreProvider),
    pantry: ref.watch(pantryServiceProvider),
    photos: ref.watch(journalPhotoStoreProvider),
    clock: ref.watch(clockProvider),
    statsSettings: ref.watch(statsSettingsStoreProvider),
  ),
);

/// Sau khi khôi phục: bù tiến độ học từ lịch sử nấu (file sao lưu cũ không có
/// tiến độ). Lỗi lộ trình không được làm hỏng việc khôi phục đã xong.
Future<void> backfillSkillsAfterRestore(WidgetRef ref) async {
  // Đọc provider trước khi await: màn có thể đóng trong lúc chờ.
  final service = ref.read(skillServiceProvider);
  final revision = ref.read(skillRevisionProvider.notifier);
  try {
    if (await service.backfill() > 0) revision.bump();
  } on Object catch (e) {
    debugPrint('Không bù được tiến độ học: $e');
  }
}

/// Sau khi khôi phục: làm mới mọi màn đọc dữ liệu vừa bị thay đổi.
void refreshAfterRestore(WidgetRef ref) {
  ref.read(recipeRevisionProvider.notifier).bump();
  ref.read(planRevisionProvider.notifier).bump();
  ref.read(journalRevisionProvider.notifier).bump();
  ref.read(skillRevisionProvider.notifier).bump();
  ref.invalidate(pantryItemsProvider);
  ref.invalidate(shoppingItemsProvider);
  ref.invalidate(familyProfileProvider);
  ref.invalidate(aiSettingsProvider);
  ref.invalidate(statsSettingsProvider);
}
