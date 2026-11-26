import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/clock.dart';
import '../data/content_db/content_database.dart';
import '../data/packs/pack_importer.dart';
import '../data/packs/pack_repository.dart';
import '../data/packs/pack_storage.dart';
import '../data/progress_db/progress_database.dart';
import '../data/settings/settings_repository.dart';

/// Gói các phụ thuộc cấp ứng dụng, dựng một lần trong `main()` và đưa vào Riverpod bằng override.
/// Test dựng bằng DB in-memory + thư mục tạm.
class AppEnv {
  AppEnv({
    required this.clock,
    required this.content,
    required this.progress,
    required this.storage,
    required this.initialSettings,
  })  : importer = PackImporter(storage: storage, content: content, clock: clock),
        packRepository = PackRepository(content: content, storage: storage),
        settingsRepository = SettingsRepository(progress);

  final Clock clock;
  final ContentDatabase content;
  final ProgressDatabase progress;
  final PackStorage storage;
  final AppSettingsData initialSettings;
  final PackImporter importer;
  final PackRepository packRepository;
  final SettingsRepository settingsRepository;

  /// Mở app thật: 2 file SQLite riêng (`content.db`, `progress.db`) trong thư mục dữ liệu của app,
  /// dọn rác của lần chạy trước (§4.2 bước 7), nạp cài đặt.
  static Future<AppEnv> open({Clock clock = const SystemClock()}) async {
    final support = await getApplicationSupportDirectory();
    final dbDir = Directory(p.join(support.path, 'databases'))..createSync(recursive: true);
    final cache = await getTemporaryDirectory();
    final storage = PackStorage(
      packsRoot: Directory(p.join(support.path, 'packs')),
      cacheDir: Directory(p.join(cache.path, 'jpack_cache')),
    )..ensureDirs();

    QueryExecutor open(String file) =>
        driftDatabase(name: file, native: DriftNativeOptions(databasePath: () async => p.join(dbDir.path, '$file.db')));

    final content = ContentDatabase(open('content'));
    final progress = ProgressDatabase(open('progress'));
    final settings = await SettingsRepository(progress).load();
    final env = AppEnv(clock: clock, content: content, progress: progress, storage: storage, initialSettings: settings);
    await env.importer.cleanupLeftovers();
    return env;
  }
}
