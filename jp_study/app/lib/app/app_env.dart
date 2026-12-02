import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/clock.dart';
import '../data/backup/progress_db_host.dart';
import '../data/content_db/content_database.dart';
import '../data/packs/pack_importer.dart';
import '../data/packs/pack_repository.dart';
import '../data/packs/pack_storage.dart';
import '../data/progress_db/progress_database.dart';
import '../data/settings/settings_repository.dart';

ProgressDatabase openProgressDatabaseFile(File file) => ProgressDatabase(
  driftDatabase(
    name: 'progress',
    native: DriftNativeOptions(databasePath: () async => file.path),
  ),
);

/// Gói các phụ thuộc cấp ứng dụng, dựng một lần trong `main()` và đưa vào Riverpod bằng override.
/// Test dựng bằng DB in-memory + thư mục tạm.
///
/// `progress` có thể bị thay khi khôi phục sao lưu ([reopenProgress]); provider đọc qua `progressDbProvider`.
class AppEnv implements ProgressDbHost {
  AppEnv({
    required this.clock,
    required this.content,
    required this._progress,
    required this.storage,
    required this.initialSettings,
    this.progressFile,
    this.openProgress,
  }) : importer = PackImporter(storage: storage, content: content, clock: clock),
       packRepository = PackRepository(content: content, storage: storage);

  final Clock clock;
  final ContentDatabase content;
  ProgressDatabase _progress;
  final PackStorage storage;

  /// Cài đặt nạp lúc mở app; cập nhật lại sau khi khôi phục sao lưu.
  AppSettingsData initialSettings;
  final PackImporter importer;
  final PackRepository packRepository;

  /// File `progress.db` thật và hàm mở lại nó (null trong test dùng DB in-memory → không khôi phục được).
  @override
  final File? progressFile;
  final ProgressDatabase Function(File file)? openProgress;

  @override
  ProgressDatabase get progress => _progress;

  SettingsRepository get settingsRepository => SettingsRepository(_progress);

  @override
  Future<void> reopenProgress() async {
    final file = progressFile;
    final opener = openProgress;
    if (file == null || opener == null) throw StateError('Môi trường này không hỗ trợ mở lại progress.db');
    _progress = createWithoutMultiDbWarning(() => opener(file));
    initialSettings = await SettingsRepository(_progress).load();
  }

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

    QueryExecutor open(String file) => driftDatabase(
      name: file,
      native: DriftNativeOptions(databasePath: () async => p.join(dbDir.path, '$file.db')),
    );

    final content = ContentDatabase(open('content'));
    final progressFile = File(p.join(dbDir.path, 'progress.db'));
    final progress = openProgressDatabaseFile(progressFile);
    final settings = await SettingsRepository(progress).load();
    final env = AppEnv(
      clock: clock,
      content: content,
      progress: progress,
      storage: storage,
      initialSettings: settings,
      progressFile: progressFile,
      openProgress: openProgressDatabaseFile,
    );
    await env.importer.cleanupLeftovers();
    return env;
  }
}
