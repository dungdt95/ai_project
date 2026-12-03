import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/database/app_database.dart';
import 'core/services/image_service.dart';
import 'core/services/journal_photo_store.dart';
import 'core/services/timer_notification_service.dart';
import 'core/utils/clock.dart';
import 'data/journal_providers.dart';
import 'data/plan_providers.dart';
import 'data/providers.dart';
import 'data/recipe_repository.dart';
import 'data/seed_loader.dart';
import 'data/share_plus_service.dart';
import 'data/skill_repository.dart';
import 'data/skill_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final db = await AppDatabase.open();

  // Seed lỗi không được làm app không mở được; kho món có thể trống nhưng màn vẫn báo rõ.
  try {
    await SeedLoader(
      repository: RecipeRepository(db, const SystemClock()),
      prefs: prefs,
      loadAsset: () => rootBundle.loadString(SeedLoader.assetPath),
    ).run();
  } on Object catch (e) {
    debugPrint('Không nạp được dữ liệu món có sẵn: $e');
  }

  // Backfill tiến độ học từ lịch sử nấu cũ (1 lần); lỗi không chặn mở app.
  try {
    await SkillService(
      repository: SkillRepository(db, const SystemClock()),
      prefs: prefs,
      loadAsset: () => rootBundle.loadString(SkillService.assetPath),
    ).backfillOnce();
  } on Object catch (e) {
    debugPrint('Không bù được tiến độ học: $e');
  }

  // init() tự bắt lỗi: thông báo hỏng không được làm app không mở được.
  final notifications = LocalTimerNotificationService();
  await notifications.init();

  // Ảnh nhật ký nằm trong thư mục app (không phải đường dẫn tạm của picker).
  final docs = await getApplicationDocumentsDirectory();
  final images = PluginImageService();
  final photos = FileJournalPhotoStore(
    docs,
    compress: (raw) => images.compress(raw, dimension: 1280, quality: 80),
  );

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        timerNotificationServiceProvider.overrideWithValue(notifications),
        shareServiceProvider.overrideWithValue(const SharePlusService()),
        journalPhotoStoreProvider.overrideWithValue(photos),
      ],
      child: const BepNhaApp(),
    ),
  );
}
