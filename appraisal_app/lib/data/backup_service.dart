import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/database/app_database.dart';
import '../core/utils/clock.dart';
import 'backup_zip.dart';

/// Lỗi sao lưu/khôi phục; [message] là tiếng Việt, hiển thị được.
class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => 'BackupException: $message';
}

const String _newerVersionMessage =
    'Bản sao lưu này được tạo bởi phiên bản mới hơn của ứng dụng. '
    'Hãy cập nhật ứng dụng rồi thử lại.';

/// `manifest.json` trong file sao lưu.
class BackupManifest {
  const BackupManifest({
    required this.createdAt,
    required this.dbVersion,
    required this.itemCount,
    required this.photoCount,
  });

  static const String appId = 'giamdinh';
  static const int currentFormat = 1;

  /// Kiểm tra từng trường; sai → [BackupException] tiếng Việt.
  factory BackupManifest.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const BackupException(
        'Manifest của bản sao lưu không đúng định dạng.',
      );
    }
    if (raw['app'] != appId) {
      throw const BackupException(
        'Đây không phải bản sao lưu của Giám Định AI.',
      );
    }
    final format = raw['format'];
    if (format is! int || format < 1) {
      throw const BackupException(
        'Manifest của bản sao lưu không đúng định dạng.',
      );
    }
    if (format > currentFormat) {
      throw const BackupException(_newerVersionMessage);
    }
    final dbVersion = raw['dbVersion'];
    final itemCount = raw['itemCount'];
    final photoCount = raw['photoCount'];
    final createdAt = raw['createdAt'];
    if (dbVersion is! int ||
        dbVersion < 1 ||
        itemCount is! int ||
        itemCount < 0 ||
        photoCount is! int ||
        photoCount < 0 ||
        createdAt is! String) {
      throw const BackupException(
        'Manifest của bản sao lưu thiếu hoặc sai thông tin.',
      );
    }
    if (dbVersion > AppDatabase.version) {
      throw const BackupException(_newerVersionMessage);
    }
    return BackupManifest(
      createdAt: createdAt,
      dbVersion: dbVersion,
      itemCount: itemCount,
      photoCount: photoCount,
    );
  }

  /// ISO-8601 (UTC).
  final String createdAt;
  final int dbVersion;
  final int itemCount;
  final int photoCount;

  DateTime? get createdAtTime => DateTime.tryParse(createdAt)?.toLocal();

  Map<String, Object?> toJson() => {
    'app': appId,
    'format': currentFormat,
    'createdAt': createdAt,
    'dbVersion': dbVersion,
    'itemCount': itemCount,
    'photoCount': photoCount,
  };
}

/// Tiến trình hiển thị: [fraction] null = không xác định.
class BackupProgress {
  const BackupProgress(this.message, [this.fraction]);

  final String message;
  final double? fraction;
}

class BackupResult {
  const BackupResult({
    required this.file,
    required this.manifest,
    required this.sizeBytes,
  });

  final File file;
  final BackupManifest manifest;
  final int sizeBytes;
}

/// Kết quả khôi phục. [database] luôn là kết nối đang dùng được: dữ liệu mới nếu
/// [restored], hoặc dữ liệu cũ đã được phục hồi khi thất bại giữa chừng.
class RestoreOutcome {
  const RestoreOutcome({
    required this.restored,
    required this.database,
    required this.message,
    this.manifest,
  });

  final bool restored;
  final Database database;
  final String message;
  final BackupManifest? manifest;
}

/// Sao lưu / khôi phục toàn bộ dữ liệu (DB + ảnh) thành một file zip.
///
/// Không đụng tới kho khoá bảo mật nên file không thể chứa API key; cài đặt
/// model/tiền tệ (SharedPreferences) cũng không nằm trong bản sao lưu.
///
/// Cách chụp DB: `VACUUM INTO` cần SQLite ≥ 3.27 mà Android 7–10 chỉ có bản cũ hơn,
/// nên checkpoint WAL rồi chép file trong một transaction (giữ khoá ghi → không có
/// ghi dở trong lúc chép), an toàn trên mọi phiên bản.
class BackupService {
  BackupService({
    required this._database,
    required this._supportDir,
    required this._tempDir,
    required this._openDatabase,
    required this._clock,
    this._factory,
    this._swapHook,
    Future<int?> Function(String path)? freeSpace,
  }) : _freeSpace = freeSpace ?? _dfFreeBytes;

  /// Kết nối đang dùng.
  final Database Function() _database;
  final Future<Directory> Function() _supportDir;
  final Future<Directory> Function() _tempDir;
  final Future<Database> Function() _openDatabase;
  final Clock _clock;
  final DatabaseFactory? _factory;

  /// Chỉ để test: gọi sau từng bước thay thế (`dbMoved`, `itemsMoved`, `installed`, `opened`).
  final Future<void> Function(String step)? _swapHook;

  /// Dung lượng trống (byte) của thư mục chứa [path]; null = không lấy được (bỏ qua kiểm tra).
  final Future<int?> Function(String path) _freeSpace;

  static const String _stageDirName = 'restore_tmp';
  static const String _markerName = 'restore.marker';
  static const String _markerSwap = 'swap';
  static const String _markerCommitted = 'committed';
  static const List<String> _dbSuffixes = ['', '-wal', '-shm', '-journal'];

  String backupFileName() {
    final t = _clock.now();
    return 'giamdinh-backup-${DateFormat('yyyyMMdd-HHmm').format(t)}.zip';
  }

  // ---- Tạo bản sao lưu ----

  Future<BackupResult> createBackup({
    void Function(BackupProgress progress)? onProgress,
  }) async {
    final db = _database();
    final temp = await _tempDir();
    final work = Directory(p.join(temp.path, 'giamdinh_backup_work'));
    try {
      onProgress?.call(const BackupProgress('Đang chuẩn bị dữ liệu…'));
      await _deleteIfExists(work);
      await work.create(recursive: true);
      await _deleteOldBackups(temp);

      try {
        await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
      } on DatabaseException {
        // Không bật WAL: bỏ qua.
      }
      final stagedDb = p.join(work.path, backupDbName);
      await db.transaction((txn) async {
        await File(db.path).copy(stagedDb);
      });
      final itemCount =
          Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM items'),
          ) ??
          0;
      final itemsDir = p.join((await _supportDir()).path, 'items');
      final photoCount = await _countFiles(Directory(itemsDir));
      final manifest = BackupManifest(
        createdAt: _clock.now().toUtc().toIso8601String(),
        dbVersion: AppDatabase.version,
        itemCount: itemCount,
        photoCount: photoCount,
      );
      final zipPath = p.join(temp.path, backupFileName());
      onProgress?.call(const BackupProgress('Đang nén dữ liệu…', 0));
      final error = await writeBackupZip(
        zipPath: zipPath,
        manifestText: jsonEncode(manifest.toJson()),
        dbFile: stagedDb,
        itemsDir: itemsDir,
        onProgress: (f) =>
            onProgress?.call(BackupProgress('Đang nén dữ liệu…', f)),
      );
      if (error != null) throw BackupException(error);
      final file = File(zipPath);
      return BackupResult(
        file: file,
        manifest: manifest,
        sizeBytes: await file.length(),
      );
    } on BackupException {
      rethrow;
    } on Object catch (e) {
      debugPrint('Lỗi tạo bản sao lưu: ${e.runtimeType}');
      throw const BackupException(
        'Không tạo được bản sao lưu. Hãy kiểm tra dung lượng trống rồi thử lại.',
      );
    } finally {
      await _deleteIfExists(work);
    }
  }

  Future<void> _deleteOldBackups(Directory temp) async {
    try {
      await for (final e in temp.list(followLinks: false)) {
        if (e is File &&
            p.basename(e.path).startsWith('giamdinh-backup-') &&
            e.path.endsWith('.zip')) {
          await e.delete();
        }
      }
    } on Object {
      // Dọn bản cũ là việc phụ: lỗi thì bỏ qua.
    }
  }

  Future<int> _countFiles(Directory dir) async {
    if (!await dir.exists()) return 0;
    var n = 0;
    await for (final e in dir.list(recursive: true, followLinks: false)) {
      if (e is File) n++;
    }
    return n;
  }

  /// Xoá file zip nằm trong thư mục tạm (bản chọn từ hệ thống đã được chép vào cache).
  Future<void> discardIfTemporary(String path) async {
    try {
      final temp = await _tempDir();
      final file = File(path);
      if (p.isWithin(temp.path, path) && await file.exists()) {
        await file.delete();
      }
    } on Object {
      // Chỉ là dọn dẹp.
    }
  }

  // ---- Khôi phục ----

  /// Kiểm tra file zip (zip hợp lệ, đường dẫn an toàn, manifest). Không đụng dữ liệu.
  Future<BackupManifest> inspect(String zipPath) async =>
      (await _inspectRaw(zipPath)).manifest;

  Future<({BackupManifest manifest, int totalBytes})> _inspectRaw(
    String zipPath,
  ) async {
    if (!await File(zipPath).exists()) {
      throw const BackupException('Không tìm thấy tệp đã chọn.');
    }
    final r = await inspectBackupZip(zipPath);
    final error = r.error;
    if (error != null) throw BackupException(error);
    final text = r.manifestText;
    final Object? json;
    try {
      json = jsonDecode(text ?? '');
    } on FormatException {
      throw const BackupException(
        'Manifest của bản sao lưu không đọc được (JSON hỏng).',
      );
    }
    return (manifest: BackupManifest.fromJson(json), totalBytes: r.totalBytes);
  }

  /// Khôi phục thay thế toàn bộ dữ liệu hiện tại bằng [zipPath].
  ///
  /// Kiểm tra và giải nén ra thư mục tạm TRƯỚC khi đụng dữ liệu thật; lỗi ở giai
  /// đoạn này ném [BackupException] và dữ liệu hiện tại nguyên vẹn. Sau đó mới đóng
  /// DB, đổi tên bản cũ làm dự phòng, đặt bản mới vào và mở lại; lỗi → phục hồi bản cũ.
  Future<RestoreOutcome> restore(
    String zipPath, {
    void Function(BackupProgress progress)? onProgress,
  }) async {
    onProgress?.call(const BackupProgress('Đang kiểm tra bản sao lưu…'));
    final inspected = await _inspectRaw(zipPath);
    final manifest = inspected.manifest;
    final support = await _supportDir();
    final stage = Directory(p.join(support.path, _stageDirName));
    // Cần chỗ cho bản giải nén (bản cũ vẫn còn cho tới khi xong).
    final free = await _freeSpace(support.path);
    if (free != null && free < inspected.totalBytes) {
      throw const BackupException(
        'Không đủ dung lượng trống để khôi phục. Hãy giải phóng bộ nhớ rồi thử lại.',
      );
    }
    try {
      await _deleteIfExists(stage);
      await stage.create(recursive: true);
      onProgress?.call(const BackupProgress('Đang giải nén…', 0));
      final error = await extractBackupZip(
        zipPath,
        stage.path,
        onProgress: (f) =>
            onProgress?.call(BackupProgress('Đang giải nén…', f)),
      );
      if (error != null) throw BackupException(error);
      await _validateExtractedDb(p.join(stage.path, backupDbName), manifest);
    } on BackupException {
      await _deleteIfExists(stage);
      rethrow;
    } on Object catch (e) {
      debugPrint('Lỗi giải nén bản sao lưu: ${e.runtimeType}');
      await _deleteIfExists(stage);
      throw const BackupException(
        'Không giải nén được bản sao lưu. Dữ liệu hiện tại vẫn được giữ nguyên.',
      );
    }
    onProgress?.call(const BackupProgress('Đang thay thế dữ liệu…'));
    return _swap(stage, support, manifest);
  }

  /// Mở bản DB đã giải nén ở chế độ chỉ đọc và kiểm tra nó là DB của app.
  Future<void> _validateExtractedDb(
    String path,
    BackupManifest manifest,
  ) async {
    const bad = BackupException(
      'Cơ sở dữ liệu trong bản sao lưu bị hỏng hoặc không đúng định dạng.',
    );
    final factory = _factory ?? databaseFactory;
    Database? db;
    try {
      db = await factory.openDatabase(
        path,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      final version = Sqflite.firstIntValue(
        await db.rawQuery('PRAGMA user_version'),
      );
      if (version == null || version < 1) throw bad;
      if (version > AppDatabase.version) {
        throw const BackupException(_newerVersionMessage);
      }
      final check = await db.rawQuery('PRAGMA quick_check');
      if (check.isEmpty || check.first.values.first != 'ok') throw bad;
      final tables = {
        for (final r in await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table'",
        ))
          r['name'],
      };
      const required = ['items', 'checks', 'check_photos', 'chat_messages'];
      if (!required.every(tables.contains)) throw bad;
    } on BackupException {
      rethrow;
    } on Object {
      throw bad;
    } finally {
      await db?.close();
    }
  }

  Future<RestoreOutcome> _swap(
    Directory stage,
    Directory support,
    BackupManifest manifest,
  ) async {
    final oldDb = _database();
    final dbPath = oldDb.path;
    final itemsDir = p.join(support.path, 'items');
    final marker = File(p.join(support.path, _markerName));
    Database? fresh;
    try {
      await _writeMarker(marker, _markerSwap);
      await oldDb.close();
      // Bản dự phòng cũ còn sót (nếu có) không còn giá trị.
      for (final s in _dbSuffixes) {
        await _deleteFile('$dbPath$s.bak');
      }
      await _deleteIfExists(Directory('$itemsDir.bak'));

      for (final s in _dbSuffixes) {
        final f = File('$dbPath$s');
        if (await f.exists()) await _move(f.path, '$dbPath$s.bak');
      }
      await _swapHook?.call('dbMoved');
      if (await Directory(itemsDir).exists()) {
        await _move(itemsDir, '$itemsDir.bak');
      }
      await _swapHook?.call('itemsMoved');

      await Directory(p.dirname(dbPath)).create(recursive: true);
      await _move(p.join(stage.path, backupDbName), dbPath);
      final stagedItems = p.join(stage.path, 'items');
      if (await Directory(stagedItems).exists()) {
        await _move(stagedItems, itemsDir);
      } else {
        await Directory(itemsDir).create(recursive: true);
      }
      await _swapHook?.call('installed');

      fresh = await _openDatabase();
      await fresh.rawQuery('SELECT COUNT(*) FROM items');
      await _swapHook?.call('opened');

      final items =
          Sqflite.firstIntValue(
            await fresh.rawQuery('SELECT COUNT(*) FROM items'),
          ) ??
          0;
      final photoRows =
          Sqflite.firstIntValue(
            await fresh.rawQuery('SELECT COUNT(*) FROM check_photos'),
          ) ??
          0;
      // Từ đây dữ liệu mới là bản chính thức: ghi trạng thái TRƯỚC khi xoá bất kỳ .bak nào.
      await _writeMarker(marker, _markerCommitted);
      await _cleanupAfterSuccess(dbPath, itemsDir, stage, marker);
      return RestoreOutcome(
        restored: true,
        database: fresh,
        manifest: manifest,
        message: 'Đã khôi phục $items hồ sơ và $photoRows ảnh.',
      );
    } on Object catch (e) {
      debugPrint(
        'Khôi phục thất bại, đang phục hồi dữ liệu cũ: ${e.runtimeType}',
      );
      try {
        await fresh?.close();
      } on Object {
        // đã đóng hoặc hỏng: bỏ qua
      }
      try {
        await _rollback(dbPath: dbPath, support: support);
        final recovered = await _openDatabase();
        return RestoreOutcome(
          restored: false,
          database: recovered,
          message:
              'Không khôi phục được dữ liệu. Dữ liệu cũ đã được giữ nguyên.',
        );
      } on Object catch (e2) {
        debugPrint('Không phục hồi được dữ liệu cũ: ${e2.runtimeType}');
        throw const BackupException(
          'Khôi phục thất bại và không mở lại được dữ liệu. '
          'Hãy đóng và mở lại ứng dụng.',
        );
      }
    }
  }

  Future<void> _cleanupAfterSuccess(
    String dbPath,
    String itemsDir,
    Directory stage,
    File marker,
  ) async {
    try {
      for (final s in _dbSuffixes) {
        await _deleteFile('$dbPath$s.bak');
      }
      await _deleteIfExists(Directory('$itemsDir.bak'));
      await _deleteIfExists(stage);
      await _deleteFile(marker.path);
    } on Object {
      // Dữ liệu mới đã dùng được; phần dư sẽ được dọn ở lần khởi động sau.
    }
  }

  /// Trả dữ liệu về bản cũ: xoá bản mới (nếu đã đặt vào) rồi đổi tên `.bak` về.
  static Future<void> _rollback({
    required String dbPath,
    required Directory support,
  }) async {
    final itemsDir = p.join(support.path, 'items');
    for (final s in _dbSuffixes) {
      final bak = File('$dbPath$s.bak');
      if (await bak.exists()) {
        await _deleteFile('$dbPath$s');
        await _move(bak.path, '$dbPath$s');
      }
    }
    final itemsBak = Directory('$itemsDir.bak');
    if (await itemsBak.exists()) {
      await _deleteIfExists(Directory(itemsDir));
      await _move(itemsBak.path, itemsDir);
    }
    await _deleteIfExists(Directory(p.join(support.path, _stageDirName)));
    await _deleteFile(p.join(support.path, _markerName));
  }

  /// Gọi khi khởi động, TRƯỚC khi mở DB: nếu lần khôi phục trước bị ngắt giữa chừng
  /// (còn file đánh dấu) thì trả dữ liệu về bản cũ.
  static Future<void> recoverInterrupted({
    required String dbPath,
    required Directory support,
  }) async {
    final marker = File(p.join(support.path, _markerName));
    if (!await marker.exists()) return;
    var committed = false;
    try {
      committed = (await marker.readAsString()).trim() == _markerCommitted;
    } on Object {
      committed = false; // hỏng/rỗng/nhị phân: coi như chưa xong → phục hồi
    }
    // Không còn DB cũ (.bak chính) thì không thể về bản cũ mà không lẫn dữ liệu:
    // bản mới đã đặt xong, chỉ dọn phần dư.
    if (!committed && !await File('$dbPath.bak').exists()) committed = true;
    if (committed) {
      await _finishCommitted(dbPath: dbPath, support: support);
    } else {
      await _rollback(dbPath: dbPath, support: support);
    }
  }

  static Future<void> _finishCommitted({
    required String dbPath,
    required Directory support,
  }) async {
    for (final s in _dbSuffixes) {
      await _deleteFile('$dbPath$s.bak');
    }
    await _deleteIfExists(Directory(p.join(support.path, 'items.bak')));
    await _deleteIfExists(Directory(p.join(support.path, _stageDirName)));
    await _deleteFile(p.join(support.path, _markerName));
  }

  /// Ghi marker an toàn: file tạm rồi đổi tên đè.
  static Future<void> _writeMarker(File marker, String state) async {
    final tmp = File('${marker.path}.tmp');
    await tmp.writeAsString(state, flush: true);
    await tmp.rename(marker.path);
  }

  /// Dung lượng trống qua `df -k` (Android/Linux); không chạy được → null.
  static Future<int?> _dfFreeBytes(String path) async {
    if (Platform.isWindows) return null;
    try {
      final r = await Process.run('df', ['-k', path]);
      if (r.exitCode != 0) return null;
      final lines = (r.stdout as String).trim().split('\n');
      if (lines.length < 2) return null;
      final cols = lines.last.trim().split(RegExp(r'\s+'));
      if (cols.length < 4) return null;
      final kb = int.tryParse(cols[3]);
      return kb == null ? null : kb * 1024;
    } on Object {
      return null;
    }
  }

  static Future<void> _move(String from, String to) async {
    final isDir = await FileSystemEntity.isDirectory(from);
    try {
      if (isDir) {
        await Directory(from).rename(to);
      } else {
        await File(from).rename(to);
      }
    } on FileSystemException {
      if (isDir) {
        await _copyDir(Directory(from), Directory(to));
        await Directory(from).delete(recursive: true);
      } else {
        await File(from).copy(to);
        await File(from).delete();
      }
    }
  }

  static Future<void> _copyDir(Directory from, Directory to) async {
    await to.create(recursive: true);
    await for (final e in from.list(followLinks: false)) {
      final target = p.join(to.path, p.basename(e.path));
      if (e is Directory) {
        await _copyDir(e, Directory(target));
      } else if (e is File) {
        await e.copy(target);
      }
    }
  }

  static Future<void> _deleteIfExists(Directory dir) async {
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  static Future<void> _deleteFile(String path) async {
    final f = File(path);
    if (await f.exists()) await f.delete();
  }
}
