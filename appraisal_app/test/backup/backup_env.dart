import 'dart:io';
import 'dart:typed_data';

import 'package:appraisal_app/core/database/app_database.dart';
import 'package:appraisal_app/data/backup_service.dart';
import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/photo_store.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import '../helpers/image_fixtures.dart';

/// Môi trường sao lưu thật: DB file + thư mục ảnh + thư mục tạm trong thư mục tạm của hệ điều hành.
class BackupEnv {
  BackupEnv._(this.root, this.support, this.temp, this.dbPath, this.db);

  final Directory root;
  final Directory support;
  final Directory temp;
  final String dbPath;
  Database db;

  FakeClock clock = FakeClock(DateTime(2026, 12, 5, 9, 30));
  bool failNextOpen = false;
  int opens = 0;
  Future<void> Function(String step)? hook;

  static Future<BackupEnv> create() async {
    sqfliteFfiInit();
    final root = await Directory.systemTemp.createTemp('backup_env_');
    final support = Directory(p.join(root.path, 'files'))..createSync();
    final temp = Directory(p.join(root.path, 'cache'))..createSync();
    final dbDir = Directory(p.join(root.path, 'databases'))..createSync();
    final dbPath = p.join(dbDir.path, AppDatabase.fileName);
    final db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: dbPath,
    );
    return BackupEnv._(root, support, temp, dbPath, db);
  }

  late final PhotoStore store = PhotoStore(() async => support);

  ItemRepository get repo =>
      ItemRepository(db: db, photos: store, clock: clock);

  late final BackupService service = BackupService(
    database: () => db,
    supportDir: () async => support,
    tempDir: () async => temp,
    openDatabase: () async {
      opens++;
      if (failNextOpen) {
        failNextOpen = false;
        throw StateError('mở DB lỗi (giả lập)');
      }
      return AppDatabase.open(factory: databaseFactoryFfi, path: dbPath);
    },
    clock: clock,
    factory: databaseFactoryFfi,
    swapHook: (step) async => hook?.call(step),
  );

  /// Tạo hồ sơ [title] với [photos] ảnh có nội dung riêng; trả về id hồ sơ.
  Future<String> addItem(String title, {int photos = 2, int seed = 0}) async {
    final r = repo;
    final draft = await r.createDraft('plant');
    await r.updateInfo(
      draft.item.id,
      title: title,
      notes: 'ghi chú $title',
      tags: const [],
    );
    for (var i = 0; i < photos; i++) {
      await r.addPhoto(
        checkId: draft.check.id,
        slotId: i == 0 ? 'whole' : null,
        jpegBytes: ImageFixtures.jpg(
          ImageFixtures.checker(width: 120, height: 90, cell: 4 + seed + i),
        ),
        width: 120,
        height: 90,
        quality: ImageQuality.unknown,
      );
    }
    await r.saveAnalysis(
      checkId: draft.check.id,
      identifyJson: {
        'isAnalyzable': true,
        'categoryId': 'plant',
        'name': title,
        'identifyConfidence': 90,
        'possiblyDangerous': false,
        'keyFeatures': <String>[],
      },
      resultJson: {
        'summary': 'Tóm tắt $title',
        'confidence': 80,
        'photoIds': <String>[],
      },
      policyNotes: const [],
      model: 'm',
      promptVersion: 'v',
    );
    return draft.item.id;
  }

  /// Ảnh chụp nhanh dữ liệu: mọi dòng các bảng + nội dung mọi file ảnh.
  Future<Map<String, Object?>> snapshot() async {
    final tables = <String, Object?>{};
    for (final t in ['items', 'checks', 'check_photos', 'chat_messages']) {
      final rows = await db.query(t, orderBy: 'id');
      tables[t] = [for (final r in rows) Map<String, Object?>.of(r)];
    }
    final files = <String, List<int>>{};
    final items = Directory(p.join(support.path, 'items'));
    if (items.existsSync()) {
      for (final e in items.listSync(recursive: true)) {
        if (e is File) {
          files[p.relative(e.path, from: items.path).replaceAll('\\', '/')] = e
              .readAsBytesSync();
        }
      }
    }
    return {'tables': tables, 'files': files};
  }

  /// Còn sót file dự phòng/tạm của lần khôi phục không.
  List<String> leftovers() => [
    for (final e in root.listSync(recursive: true))
      if (e.path.endsWith('.bak') ||
          p.basename(e.path) == 'restore_tmp' ||
          p.basename(e.path) == 'restore.marker')
        e.path,
  ];

  Future<void> dispose() async {
    try {
      await db.close();
    } on Object {
      // đã đóng
    }
    await root.delete(recursive: true);
  }
}

/// Tạo file zip tuỳ ý (kể cả bản độc hại) trong [dir].
String writeZip(Directory dir, String name, List<ArchiveFile> files) {
  final archive = Archive();
  for (final f in files) {
    archive.add(f);
  }
  final bytes = ZipEncoder().encode(archive);
  final path = p.join(dir.path, name);
  File(path).writeAsBytesSync(bytes);
  return path;
}

ArchiveFile textEntry(String name, String text) =>
    ArchiveFile.string(name, text);

ArchiveFile bytesEntry(String name, List<int> bytes) =>
    ArchiveFile.bytes(name, Uint8List.fromList(bytes));

String manifestText({
  Object? app = 'giamdinh',
  Object? format = 1,
  Object? dbVersion = 1,
  Object? createdAt = '2026-12-05T02:30:00.000Z',
  Object? itemCount = 1,
  Object? photoCount = 1,
}) =>
    '{"app":${_j(app)},"format":${_j(format)},"createdAt":${_j(createdAt)},'
    '"dbVersion":${_j(dbVersion)},"itemCount":${_j(itemCount)},"photoCount":${_j(photoCount)}}';

String _j(Object? v) => v is String ? '"$v"' : '$v';
