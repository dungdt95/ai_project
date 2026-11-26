import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:drift/native.dart';
import 'package:jpack_core/jpack_io.dart';
import 'package:path/path.dart' as p;

import '../../core/clock.dart';
import '../progress_db/progress_database.dart';
import '../settings/settings_repository.dart';
import 'backup_meta.dart';
import 'progress_db_host.dart';

const _dbEntry = 'progress.db';
const _metaEntry = 'meta.json';
const _maxBackupBytes = 1024 * 1024 * 1024;

typedef _Counts = ({int cards, int attempts, int notes});

/// Kết quả kiểm tra một file `.jpbackup` (đã giải nén vào thư mục tạm, chưa đụng DB hiện tại).
class BackupPreview {
  BackupPreview({required this.meta, required this.dir});

  /// Số liệu THỰC TẾ đếm từ DB trong bản sao lưu (không tin `meta.json`).
  final BackupMeta meta;
  final Directory dir;

  File get dbFile => File(p.join(dir.path, _dbEntry));

  void dispose() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  }
}

/// Sao lưu/khôi phục `progress.db` (M5.1). Không bao giờ đụng `content.db` hay thư mục gói.
class BackupService {
  BackupService({required this.host, required this.workDir, required this.clock, required this.appVersion});

  final ProgressDbHost host;

  /// Thư mục tạm riêng của sao lưu (nằm trong cache).
  final Directory workDir;
  final Clock clock;
  final String appVersion;

  static var _seq = 0;

  /// Xoá thư mục tạm còn sót (gọi khi không có thao tác nào đang chạy).
  void cleanupLeftovers() {
    if (workDir.existsSync()) workDir.deleteSync(recursive: true);
  }

  Directory _newTempDir(String prefix) =>
      Directory(p.join(workDir.path, '${prefix}_${clock.nowMs()}_${_seq++}'))..createSync(recursive: true);

  /// Tạo file `.jpbackup` (zip: `progress.db` + `meta.json`) trong thư mục tạm; người gọi tự xoá sau khi dùng.
  /// `VACUUM INTO` cho bản chụp nhất quán mà không phải sao chép file đang mở.
  Future<File> createBackup() async {
    final db = host.progress;
    final tmp = _newTempDir('backup');
    try {
      final snapshot = File(p.join(tmp.path, _dbEntry));
      await db.customStatement('VACUUM INTO ?', [snapshot.path]);
      final counts = await _counts(db);
      final meta = BackupMeta(
        backupVersion: backupFormatVersion,
        progressSchemaVersion: db.schemaVersion,
        createdAt: clock.now(),
        appVersion: appVersion,
        cardCount: counts.cards,
        attemptCount: counts.attempts,
        noteCount: counts.notes,
      );
      final metaFile = File(p.join(tmp.path, _metaEntry))..writeAsStringSync(meta.toJsonString());
      final out = File(p.join(workDir.path, backupFileName(clock.now())));
      if (out.existsSync()) out.deleteSync();
      final enc = ZipFileEncoder()..create(out.path);
      await enc.addFile(snapshot, _dbEntry);
      await enc.addFile(metaFile, _metaEntry);
      await enc.close();
      return out;
    } on Object catch (e) {
      throw BackupException('Không tạo được bản sao lưu: $e');
    } finally {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    }
  }

  /// Ghi nhận đã sao lưu thành công (để banner nhắc sao lưu biến mất).
  Future<void> recordBackupDone() => host.progress.setSetting(SettingKeys.lastBackupAt, clock.nowMs().toString());

  /// Giải nén vào thư mục tạm và kiểm tra: zip hợp lệ/an toàn, đúng 2 entry, `meta.json`, SQLite hợp lệ,
  /// `PRAGMA integrity_check`, schema không mới hơn app, đủ bảng. Lỗi → [BackupException]; DB hiện tại không bị đụng.
  Future<BackupPreview> inspect(File backup) async {
    if (!backup.existsSync() || backup.lengthSync() == 0) {
      throw const BackupException('Không đọc được file sao lưu (file không tồn tại hoặc rỗng).');
    }
    final dir = _newTempDir('restore');
    try {
      try {
        await Isolate.run(() => extractJpack(backup.path, dir.path, maxBytes: _maxBackupBytes, maxEntryCount: 4));
      } on PackIoException catch (e) {
        throw BackupException('File không phải bản sao lưu JP Study hợp lệ hoặc đã bị hỏng: ${e.errors.join('; ')}');
      }
      final entries = dir.listSync();
      final names = entries.map((e) => p.basename(e.path)).toSet();
      if (entries.length != 2 || !names.containsAll({_dbEntry, _metaEntry}) || entries.any((e) => e is! File)) {
        throw const BackupException('File không đúng cấu trúc bản sao lưu (cần đúng progress.db và meta.json).');
      }
      final meta = BackupMeta.parse(File(p.join(dir.path, _metaEntry)).readAsStringSync());
      if (meta.backupVersion != backupFormatVersion) {
        throw BackupException('Định dạng sao lưu phiên bản ${meta.backupVersion} không được hỗ trợ.');
      }
      final current = host.progress.schemaVersion;
      if (meta.progressSchemaVersion > current) {
        throw BackupException(
          'Bản sao lưu được tạo bởi phiên bản app mới hơn (schema ${meta.progressSchemaVersion} > $current). '
          'Hãy cập nhật app trước khi khôi phục.',
        );
      }
      final real = await _inspectDb(File(p.join(dir.path, _dbEntry)), current);
      return BackupPreview(
        meta: BackupMeta(
          backupVersion: meta.backupVersion,
          progressSchemaVersion: meta.progressSchemaVersion,
          createdAt: meta.createdAt,
          appVersion: meta.appVersion,
          cardCount: real.cards,
          attemptCount: real.attempts,
          noteCount: real.notes,
        ),
        dir: dir,
      );
    } on Object {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
      rethrow;
    }
  }

  /// Mở thử DB tạm; drift tự nâng schema trên bản sao tạm nếu nó cũ hơn app.
  Future<_Counts> _inspectDb(File file, int currentSchema) async {
    int? userVersion;
    String? integrity;
    final db = createWithoutMultiDbWarning(
      () => ProgressDatabase(
        NativeDatabase(
          file,
          setup: (raw) {
            userVersion = raw.select('PRAGMA user_version').first.columnAt(0) as int;
            if (userVersion == 0 || userVersion! > currentSchema) return;
            integrity = raw.select('PRAGMA integrity_check').first.columnAt(0) as String;
          },
        ),
      ),
    );
    try {
      Object? failure;
      _Counts? counts;
      try {
        counts = await _counts(db);
      } on Object catch (e) {
        failure = e;
      }
      final v = userVersion;
      if (v == null) {
        throw BackupException('progress.db trong bản sao lưu không phải cơ sở dữ liệu SQLite hợp lệ ($failure).');
      }
      if (v == 0) throw const BackupException('progress.db trong bản sao lưu rỗng hoặc không phải dữ liệu JP Study.');
      if (v > currentSchema) {
        throw BackupException('progress.db trong bản sao lưu mới hơn app (schema $v > $currentSchema).');
      }
      if (integrity != 'ok') {
        throw BackupException('progress.db trong bản sao lưu bị hỏng (integrity_check: $integrity).');
      }
      if (counts == null) {
        throw BackupException('progress.db trong bản sao lưu thiếu bảng dữ liệu cần thiết ($failure).');
      }
      return counts;
    } finally {
      await db.close();
    }
  }

  Future<_Counts> _counts(ProgressDatabase db) async {
    Future<int> count(String table) async =>
        (await db.customSelect('SELECT count(*) AS n FROM $table').getSingle()).read<int>('n');
    return (
      cards: await count('srs_cards'),
      attempts: await count('exam_attempts'),
      notes: await count('personal_notes'),
    );
  }

  /// Thay `progress.db` bằng bản trong [preview]. Bản hiện tại được giữ thành `progress.db.bak`; lỗi ở bất kỳ
  /// bước nào thì trả lại bản cũ và mở lại DB. Gọi xong thì người gọi phải làm mới provider.
  Future<void> restore(BackupPreview preview) async {
    final file = host.progressFile;
    if (file == null) throw const BackupException('Thiết bị này không hỗ trợ khôi phục (DB không nằm trên file).');
    final bak = File('${file.path}.bak');
    await host.progress.close();
    // true khi bản hiện tại đã nằm an toàn ở .bak. Nếu đổi tên lỗi thì file hiện tại vẫn là bản gốc,
    // rollback KHÔNG được xoá nó (trước đây có thể mất toàn bộ tiến độ).
    var movedToBak = false;
    try {
      if (bak.existsSync()) bak.deleteSync();
      if (file.existsSync()) {
        file.renameSync(bak.path);
        movedToBak = true;
      }
      _deleteSidecars(file);
      preview.dbFile.copySync(file.path);
      await host.reopenProgress();
      await host.progress.customSelect('SELECT count(*) AS n FROM srs_cards').getSingle();
    } on Object catch (e) {
      await _rollback(file, bak, movedToBak: movedToBak);
      throw BackupException('Khôi phục thất bại, dữ liệu hiện tại đã được giữ nguyên. Chi tiết: $e');
    } finally {
      preview.dispose();
    }
  }

  Future<void> _rollback(File file, File bak, {required bool movedToBak}) async {
    try {
      await host.progress.close();
    } on Object {
      // DB mới có thể chưa mở được — bỏ qua.
    }
    try {
      if (movedToBak && bak.existsSync()) {
        if (file.existsSync()) file.deleteSync();
        _deleteSidecars(file);
        bak.renameSync(file.path);
      }
      await host.reopenProgress();
    } on Object catch (e) {
      throw BackupException(
        'Lỗi nghiêm trọng khi trả lại dữ liệu cũ: $e. Bản cũ nằm ở ${bak.path}; hãy khôi phục thủ công.',
      );
    }
  }

  void _deleteSidecars(File db) {
    for (final suffix in const ['-wal', '-shm', '-journal']) {
      final f = File('${db.path}$suffix');
      if (f.existsSync()) f.deleteSync();
    }
  }
}
