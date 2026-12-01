import 'dart:io';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../database/database_helper.dart';
import '../repositories/settings_repository.dart';

/// Backup/restore toàn bộ dữ liệu app vào một file .zip gồm:
///  - quanlynhatro.db (SQLite database: địa điểm, phòng, khách, hóa đơn...)
///  - qr/<tên ảnh> (ảnh QR thanh toán của từng địa điểm)
///  - media/... (ảnh công tơ... đường dẫn tương đối, tùy chọn)
class BackupService {
  static const String dbEntryName = 'quanlynhatro.db';
  static const String qrFolder = 'qr';
  static const String mediaFolder = 'media';

  /// Tạo file zip backup, trả về đường dẫn file zip đã ghi.
  ///
  /// Tạo xong ghi `last_backup_at` vào `settings` (dùng cho nhắc sao lưu);
  /// truyền [settings] để dùng chung bộ nhớ đệm với AppState.
  static Future<String> createBackup(
      {bool includeMedia = true, SettingsRepository? settings}) async {
    final dbPath = await DatabaseHelper.instance.getDbPath();
    final dbFile = File(dbPath);
    if (!await dbFile.exists()) {
      throw Exception('Không tìm thấy file database');
    }

    final archive = Archive();

    // 1. File database
    final dbBytes = await dbFile.readAsBytes();
    archive.addFile(ArchiveFile(dbEntryName, dbBytes.length, dbBytes));

    // 2. Ảnh QR của các địa điểm (lưu theo basename, tránh trùng)
    final db = await DatabaseHelper.instance.db;
    final rows = await db.query(
      'locations',
      columns: ['qr_image_path'],
      where: 'qr_image_path IS NOT NULL',
    );
    final seen = <String>{};
    for (final r in rows) {
      final path = r['qr_image_path'] as String?;
      if (path == null) continue;
      final f = File(path);
      if (!await f.exists()) continue;
      final base = p.basename(path);
      if (!seen.add(base)) continue;
      final bytes = await f.readAsBytes();
      archive.addFile(ArchiveFile('$qrFolder/$base', bytes.length, bytes));
    }

    // 3. Ảnh dưới media/ (giữ nguyên cấu trúc thư mục)
    if (includeMedia) {
      final docs = await getApplicationDocumentsDirectory();
      await addMediaToArchive(archive, docs);
    }

    final zipBytes = ZipEncoder().encode(archive);
    if (zipBytes == null) {
      throw Exception('Không tạo được file backup');
    }

    final dir = await getApplicationDocumentsDirectory();
    final ts = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .replaceAll('.', '-');
    final zipPath = p.join(dir.path, 'backup_$ts.zip');
    await File(zipPath).writeAsBytes(zipBytes, flush: true);
    try {
      await (settings ?? SettingsRepository())
          .set('last_backup_at', DateTime.now().toIso8601String());
    } catch (_) {
      // Không ghi được mốc sao lưu không làm hỏng việc sao lưu.
    }
    return zipPath;
  }

  /// Thêm mọi file dưới `<docsDir>/media/` vào [archive] với tên `media/...`.
  /// Trả số file đã thêm.
  static Future<int> addMediaToArchive(Archive archive, Directory docsDir) async {
    final root = Directory(p.join(docsDir.path, mediaFolder));
    if (!await root.exists()) return 0;
    var count = 0;
    await for (final e in root.list(recursive: true, followLinks: false)) {
      if (e is! File) continue;
      final rel = p.relative(e.path, from: docsDir.path).replaceAll(r'\', '/');
      final bytes = await e.readAsBytes();
      archive.addFile(ArchiveFile(rel, bytes.length, bytes));
      count++;
    }
    return count;
  }

  /// Entry `media/...` hợp lệ: bắt đầu bằng `media/`, không tuyệt đối, không `..`.
  static bool isSafeMediaEntry(String name) {
    final norm = name.replaceAll(r'\', '/');
    if (!norm.startsWith('$mediaFolder/') || norm.endsWith('/')) return false;
    if (norm.startsWith('/') || RegExp(r'^[A-Za-z]:').hasMatch(norm)) {
      return false;
    }
    return !norm.split('/').any((s) => s == '..');
  }

  /// Giải nén các entry `media/...` vào [docsDir]; bỏ qua entry không an toàn
  /// (path traversal). Trả số file đã ghi.
  static Future<int> extractMediaEntries(
      Archive archive, Directory docsDir) async {
    var count = 0;
    final rootPath = p.normalize(docsDir.path);
    for (final entry in archive) {
      if (!entry.isFile) continue;
      if (!isSafeMediaEntry(entry.name)) continue;
      final target = p.normalize(p.joinAll(
          [docsDir.path, ...entry.name.replaceAll(r'\', '/').split('/')]));
      if (!p.isWithin(rootPath, target)) continue;
      await File(target).parent.create(recursive: true);
      await File(target).writeAsBytes(entry.content as List<int>, flush: true);
      count++;
    }
    return count;
  }

  /// Đọc `PRAGMA user_version` của một file SQLite (mở read-only qua factory).
  static Future<int> readUserVersion(
      DatabaseFactory factory, String path) async {
    final db = await factory.openDatabase(path,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false));
    try {
      final rows = await db.rawQuery('PRAGMA user_version');
      return (rows.first.values.first as num?)?.toInt() ?? 0;
    } finally {
      await db.close();
    }
  }

  /// Ném lỗi nếu DB backup mới hơn phiên bản app hiểu. Không đụng DB hiện tại.
  static Future<void> assertBackupDbCompatible(
    DatabaseFactory factory,
    String path, {
    int maxVersion = DatabaseHelper.dbVersion,
  }) async {
    final int version;
    try {
      version = await readUserVersion(factory, path);
    } catch (_) {
      throw Exception('File backup không hợp lệ (không đọc được database)');
    }
    if (version > maxVersion) {
      throw Exception(
          'Bản sao lưu được tạo từ phiên bản app mới hơn, hãy cập nhật app');
    }
  }

  /// Khôi phục dữ liệu từ file zip backup. Ghi đè toàn bộ DB hiện tại.
  static Future<void> restoreBackup(String zipPath) async {
    final bytes = await File(zipPath).readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);

    ArchiveFile? dbEntry;
    final qrEntries = <ArchiveFile>[];
    for (final entry in archive) {
      if (!entry.isFile) continue;
      final name = entry.name;
      if (name.startsWith('$qrFolder/')) {
        qrEntries.add(entry);
      } else if (p.basename(name) == dbEntryName) {
        dbEntry = entry;
      }
    }
    if (dbEntry == null) {
      throw Exception('File backup không hợp lệ (thiếu database)');
    }

    final docsDir = await getApplicationDocumentsDirectory();

    // 0. Kiểm tra phiên bản DB trong backup TRƯỚC khi đụng DB hiện tại
    final tmpDir = await getTemporaryDirectory();
    final tmpFile = File(p.join(tmpDir.path,
        'restore_check_${DateTime.now().microsecondsSinceEpoch}.db'));
    try {
      await tmpFile.writeAsBytes(dbEntry.content as List<int>, flush: true);
      await assertBackupDbCompatible(databaseFactory, tmpFile.path);
    } finally {
      if (await tmpFile.exists()) {
        try {
          await tmpFile.delete();
        } catch (_) {}
      }
    }

    // 1. Đóng DB hiện tại để ghi đè file
    await DatabaseHelper.instance.closeDb();

    // 2. Ghi đè file database
    final dbPath = await DatabaseHelper.instance.getDbPath();
    await File(dbPath).writeAsBytes(dbEntry.content as List<int>, flush: true);

    // 3. Giải nén ảnh QR vào thư mục documents
    final restoredQr = <String>{};
    for (final entry in qrEntries) {
      final base = p.basename(entry.name);
      if (base.isEmpty) continue;
      await File(p.join(docsDir.path, base))
          .writeAsBytes(entry.content as List<int>, flush: true);
      restoredQr.add(base);
    }

    // 3b. Giải nén ảnh media/ (bỏ qua entry không an toàn)
    await extractMediaEntries(archive, docsDir);

    // 4. Mở lại DB và cập nhật qr_image_path theo đường dẫn máy hiện tại
    final db = await DatabaseHelper.instance.db;
    final locs = await db.query(
      'locations',
      columns: ['id', 'qr_image_path'],
      where: 'qr_image_path IS NOT NULL',
    );
    for (final loc in locs) {
      final oldPath = loc['qr_image_path'] as String?;
      if (oldPath == null) continue;
      final base = p.basename(oldPath);
      if (restoredQr.contains(base)) {
        // Trỏ lại đúng file vừa giải nén trên máy này
        await db.update(
          'locations',
          {'qr_image_path': p.join(docsDir.path, base)},
          where: 'id = ?',
          whereArgs: [loc['id']],
        );
      } else {
        // Ảnh không có trong backup → null để fallback QR mặc định
        await db.update(
          'locations',
          {'qr_image_path': null},
          where: 'id = ?',
          whereArgs: [loc['id']],
        );
      }
    }
  }
}
