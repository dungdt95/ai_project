import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value;
import 'package:jpack_core/jpack_core.dart' as core;
import 'package:jpack_core/jpack_io.dart';
import 'package:path/path.dart' as p;

import '../../core/clock.dart';
import '../content_db/content_database.dart';
import 'pack_storage.dart';

enum InstallStage { checkingFile, readingManifest, extracting, validating, writingDb, swapping, done }

class InstallProgress {
  const InstallProgress(this.stage);
  final InstallStage stage;

  String get label => switch (stage) {
        InstallStage.checkingFile => 'Đang kiểm tra tệp…',
        InstallStage.readingManifest => 'Đang đọc thông tin gói…',
        InstallStage.extracting => 'Đang giải nén…',
        InstallStage.validating => 'Đang kiểm tra nội dung gói…',
        InstallStage.writingDb => 'Đang ghi dữ liệu…',
        InstallStage.swapping => 'Đang hoàn tất…',
        InstallStage.done => 'Hoàn tất.',
      };
}

/// Lỗi cài gói; [message] là tiếng Việt, hiển thị trực tiếp cho người dùng.
class PackImportException implements Exception {
  PackImportException(this.message, {this.details = const []});

  final String message;

  /// Chi tiết (vd danh sách lỗi validator `<file> <jsonPath>: <lý do>`).
  final List<String> details;

  @override
  String toString() => details.isEmpty ? message : '$message\n${details.join('\n')}';
}

class InstallResult {
  const InstallResult({
    required this.packId,
    required this.name,
    required this.version,
    required this.previousVersion,
    required this.sizeBytes,
  });

  final String packId, name, version;

  /// Version đã cài trước đó (null nếu là cài mới).
  final String? previousVersion;
  final int sizeBytes;

  bool get isUpdate => previousVersion != null;
}

/// Hàm giải nén, trả về số byte đã ghi. Mặc định chạy trong isolate để không đơ giao diện.
typedef ExtractFn = Future<int> Function(String jpackPath, String destDir);

Future<int> extractInIsolate(String jpackPath, String destDir) => Isolate.run(() => extractJpack(jpackPath, destDir));

/// Cài/cập nhật gói theo đúng quy trình an toàn §4.2. Mọi phụ thuộc được inject.
///
/// Importer CHỦ ĐÍCH không nhận `ProgressDatabase`: không thao tác nào với gói được phép đụng tiến độ.
class PackImporter {
  PackImporter({
    required this.storage,
    required this.content,
    required this.clock,
    ExtractFn? extract,
  }) : _extract = extract ?? extractInIsolate;

  final PackStorage storage;
  final ContentDatabase content;
  final Clock clock;
  final ExtractFn _extract;

  static const _md5Marker = '.jpack_md5';
  static final _idRe = RegExp(r'^[a-z0-9][a-z0-9_]*$');

  Future<String> _md5Of(File f) async => (await md5.bind(f.openRead()).first).toString();

  /// Cài [jpack]. [expectedMd5] (Drive) lệch → từ chối. [deleteSourceFile] = true để xoá file tạm
  /// sau khi xong (kể cả khi lỗi). Lỗi ở bất kỳ bước nào → rollback DB + xoá staging + xoá file tạm.
  Future<InstallResult> install(
    File jpack, {
    String source = 'local',
    String? driveFileId,
    String? expectedMd5,
    bool deleteSourceFile = false,
    void Function(InstallProgress)? onProgress,
  }) async {
    void report(InstallStage s) => onProgress?.call(InstallProgress(s));
    Directory? staging;
    var committed = false;
    try {
      storage.ensureDirs();

      // 1. MD5 (luôn tính để lưu; lệch khi có expectedMd5 → từ chối).
      report(InstallStage.checkingFile);
      if (!jpack.existsSync()) throw PackImportException('Không tìm thấy tệp gói: ${p.basename(jpack.path)}');
      final fileMd5 = await _md5Of(jpack);
      if (expectedMd5 != null && expectedMd5.toLowerCase() != fileMd5) {
        throw PackImportException('Tệp tải về bị lỗi hoặc không toàn vẹn (MD5 không khớp). Hãy tải lại.');
      }

      // 2. Đọc riêng manifest; kiểm schema & tên gói trước khi giải nén.
      report(InstallStage.readingManifest);
      final manifest = _readManifest(jpack);
      final packId = manifest.packId;

      // 3. Giải nén streaming vào staging (giới hạn entry/dung lượng/zip-slip do extractJpack đảm bảo).
      report(InstallStage.extracting);
      staging = storage.stagingDir(packId);
      tryDeleteDir(staging);
      staging.createSync(recursive: true);
      final int size;
      try {
        size = await _extract(jpack.path, staging.path);
      } on PackIoException catch (e) {
        throw PackImportException('Không giải nén được gói.', details: e.errors);
      }
      File(p.join(staging.path, _md5Marker)).writeAsStringSync(fileMd5);

      // 4. Validate toàn bộ bằng jpack_core.
      report(InstallStage.validating);
      final result = core.validatePack(core.DirectoryPackFileSystem(staging.path), requireCounts: true);
      if (!result.ok) {
        throw PackImportException('Gói không hợp lệ (${result.errors.length} lỗi).',
            details: [for (final e in result.errors.take(20)) e.toString()]);
      }
      final data = result.content!;

      // 5. Transaction: kiểm uid thuộc gói khác → DELETE theo pack_id → INSERT → packs. Lỗi = ROLLBACK.
      String? previousVersion;
      await content.transaction(() async {
        final owners = await content.uidsOwnedByOtherPacks(packId, _allUids(data));
        if (owners.isNotEmpty) {
          throw PackImportException(
            'Gói bị từ chối: ${owners.length} uid đang thuộc gói khác.',
            details: [for (final e in owners.entries.take(10)) 'uid "${e.key}" thuộc gói "${e.value}"'],
          );
        }
        final existing = await content.getPack(packId);
        previousVersion = existing?.version;
        await content.deletePackData(packId);
        await _insertContent(packId, data);
        await content.into(content.packs).insert(PacksCompanion.insert(
              packId: packId,
              name: manifest.name,
              version: manifest.version,
              packType: manifest.packType,
              jlptLevel: Value(manifest.jlptLevel),
              source: source,
              driveFileId: Value(driveFileId),
              md5: Value(fileMd5),
              isEnabled: Value(existing?.isEnabled ?? true),
              sizeBytes: size,
              mediaDir: packId,
              installedAt: clock.nowMs(),
            ));
        report(InstallStage.writingDb);
      });
      committed = true;

      // 6. Đổi thư mục: packs/<id> → __old, __staging → packs/<id>, xoá __old.
      report(InstallStage.swapping);
      _swapDirs(packId);
      report(InstallStage.done);
      return InstallResult(
        packId: packId,
        name: manifest.name,
        version: manifest.version,
        previousVersion: previousVersion,
        sizeBytes: size,
      );
    } on PackImportException {
      rethrow;
    } catch (e) {
      throw PackImportException('Cài gói thất bại: $e');
    } finally {
      // Chưa commit → staging là rác. Đã commit mà đổi tên lỗi → giữ staging để recover() hoàn tất lần khởi động sau.
      if (staging != null && !committed) tryDeleteDir(staging);
      if (deleteSourceFile) tryDeleteFile(jpack);
    }
  }

  core.PackManifest _readManifest(File jpack) {
    final Map<String, Object?> json;
    try {
      json = readJpackManifest(jpack.path);
    } on PackIoException catch (e) {
      throw PackImportException('Tệp không phải gói .jpack hợp lệ.', details: e.errors);
    }
    final core.PackManifest m;
    try {
      m = core.PackManifest.fromJson(json);
    } on core.PackValidationError catch (e) {
      throw PackImportException('manifest.json không hợp lệ.', details: [e.toString()]);
    }
    if (m.schemaVersion != core.supportedSchemaVersion || m.minAppSchema > core.supportedSchemaVersion) {
      throw PackImportException(
          'Gói dùng schema ${m.schemaVersion} (yêu cầu app schema ≥ ${m.minAppSchema}), app này chỉ hỗ trợ ${core.supportedSchemaVersion}. Hãy cập nhật app.');
    }
    if (m.packId.length > 64 || !_idRe.hasMatch(m.packId) || m.packId.contains('__')) {
      throw PackImportException(
          'pack_id "${m.packId}" không hợp lệ (chỉ a-z, 0-9, _; không chứa "__"; tối đa 64 ký tự).');
    }
    return m;
  }

  Iterable<String> _allUids(core.PackContent d) sync* {
    for (final x in d.lessons) {
      yield x.uid;
    }
    for (final x in d.vocabs) {
      yield x.uid;
    }
    for (final x in d.kanjis) {
      yield x.uid;
    }
    for (final x in d.grammars) {
      yield x.uid;
    }
    for (final x in d.exams) {
      yield x.uid;
    }
    for (final x in d.passages) {
      yield x.uid;
    }
    for (final x in d.questions) {
      yield x.uid;
    }
  }

  String _json(Object? o) => jsonEncode(o);

  Future<void> _insertContent(String packId, core.PackContent d) async {
    await content.batch((b) {
      b.insertAll(content.lessons, [
        for (final x in d.lessons)
          LessonsCompanion.insert(uid: x.uid, packId: packId, title: x.title, orderIndex: x.orderIndex),
      ]);
      b.insertAll(content.vocabs, [
        for (final x in d.vocabs)
          VocabsCompanion.insert(
            uid: x.uid,
            packId: packId,
            lessonUid: Value(x.lessonUid),
            word: x.word,
            reading: x.reading,
            pitch: Value(x.pitch),
            hanViet: Value(x.hanViet),
            meaningVi: x.meaningVi,
            pos: Value(x.pos),
            audioPath: Value(x.audioRef),
            examplesJson: Value(_json([for (final e in x.examples) e.toJson()])),
          ),
      ]);
      b.insertAll(content.kanjis, [
        for (final x in d.kanjis)
          KanjisCompanion.insert(
            uid: x.uid,
            packId: packId,
            lessonUid: Value(x.lessonUid),
            character: x.character,
            hanViet: Value(x.hanViet),
            onyomiJson: Value(_json(x.onyomi)),
            kunyomiJson: Value(_json(x.kunyomi)),
            strokes: Value(x.strokes),
            radicalsJson: Value(_json(x.radicals)),
            meaningVi: x.meaningVi,
            mnemonicVi: Value(x.mnemonicVi),
            svgPath: Value(x.svgRef),
          ),
      ]);
      b.insertAll(content.grammars, [
        for (final x in d.grammars)
          GrammarsCompanion.insert(
            uid: x.uid,
            packId: packId,
            lessonUid: Value(x.lessonUid),
            pattern: x.pattern,
            structure: Value(x.structure),
            meaningVi: x.meaningVi,
            usageNotes: Value(x.usageNotes),
            compareNotes: Value(x.compareNotes),
            examplesJson: Value(_json([for (final e in x.examples) e.toJson()])),
            extrasJson: Value(x.extras == null ? null : _json(x.extras!.toJson())),
          ),
      ]);
      b.insertAll(content.exams, [
        for (final x in d.exams)
          ExamsCompanion.insert(
            uid: x.uid,
            packId: packId,
            title: x.title,
            jlptLevel: Value(x.jlptLevel),
            passTotal: x.passTotal,
            scoreGroupsJson: _json([for (final g in x.scoreGroups) g.toJson()]),
            sectionsJson: _json([for (final s in x.sections) s.toJson()]),
          ),
      ]);
      b.insertAll(content.passages, [
        for (final x in d.passages)
          PassagesCompanion.insert(
            uid: x.uid,
            packId: packId,
            examUid: Value(x.examUid),
            textJp: x.textJp,
            textVi: Value(x.textVi),
          ),
      ]);
      b.insertAll(content.questions, [
        for (final x in d.questions)
          QuestionsCompanion.insert(
            uid: x.uid,
            packId: packId,
            examUid: Value(x.examUid),
            sectionId: Value(x.sectionId),
            mondaiIndex: x.mondaiIndex,
            orderIndex: x.orderIndex,
            questionType: x.type,
            scoreGroup: Value(x.scoreGroup),
            points: Value(x.points),
            payloadJson: _json(x.toJson()),
            explanationVi: x.explanationVi,
            linkedUidsJson: Value(_json(x.linkedUids)),
          ),
      ]);
    });
  }

  /// `packs/ID` → `ID__old`; `ID__staging` → `packs/ID`; xoá `ID__old`. Nếu đổi tên staging lỗi thì khôi phục bản cũ.
  void _swapDirs(String packId) {
    final live = storage.packDir(packId);
    final old = storage.oldDir(packId);
    final staging = storage.stagingDir(packId);
    tryDeleteDir(old);
    try {
      if (live.existsSync()) live.renameSync(old.path);
      staging.renameSync(live.path);
    } on FileSystemException catch (e) {
      if (!live.existsSync() && old.existsSync()) old.renameSync(live.path);
      throw PackImportException(
          'Đã ghi dữ liệu nhưng chưa đổi được thư mục gói (${e.message}). Hãy khởi động lại app để hoàn tất.');
    }
    tryDeleteDir(old);
  }

  /// Dọn khi khởi động (§4.2 bước 7): file tạm trong cache, `__staging`/`__old` còn sót do crash.
  /// Nếu crash xảy ra giữa COMMIT và đổi thư mục (staging khớp md5 của dòng `packs`) thì hoàn tất việc đổi tên.
  Future<void> cleanupLeftovers() async {
    if (storage.cacheDir.existsSync()) {
      for (final e in storage.cacheDir.listSync(followLinks: false)) {
        if (e is Directory) {
          tryDeleteDir(e);
        } else if (e is File) {
          tryDeleteFile(e);
        }
      }
    }
    if (!storage.packsRoot.existsSync()) return;
    final ids = <String>{};
    for (final e in storage.packsRoot.listSync(followLinks: false)) {
      final name = p.basename(e.path);
      for (final s in [stagingSuffix, oldSuffix]) {
        if (name.endsWith(s) && name.length > s.length) ids.add(name.substring(0, name.length - s.length));
      }
    }
    for (final id in ids) {
      final row = await content.getPack(id);
      final staging = storage.stagingDir(id);
      final old = storage.oldDir(id);
      final live = storage.packDir(id);
      if (staging.existsSync()) {
        final marker = File(p.join(staging.path, _md5Marker));
        final matches = row != null && marker.existsSync() && marker.readAsStringSync().trim() == row.md5;
        if (matches) {
          try {
            tryDeleteDir(old);
            if (live.existsSync()) live.renameSync(old.path);
            staging.renameSync(live.path);
          } on FileSystemException {
            if (!live.existsSync() && old.existsSync()) old.renameSync(live.path);
          }
        } else {
          tryDeleteDir(staging);
        }
      }
      if (old.existsSync()) {
        // Crash giữa 2 lần đổi tên: bản đang dùng biến mất, khôi phục từ __old nếu DB vẫn có gói.
        if (!live.existsSync() && row != null) {
          old.renameSync(live.path);
        } else {
          tryDeleteDir(old);
        }
      }
    }
  }
}
