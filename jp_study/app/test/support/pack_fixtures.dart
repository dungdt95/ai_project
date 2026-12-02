import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:drift/native.dart';
import 'package:jpack_builder/jpack_builder.dart';
import 'package:jpstudy/core/clock.dart';
import 'package:jpstudy/data/content_db/content_database.dart';
import 'package:jpstudy/data/packs/pack_importer.dart';
import 'package:jpstudy/data/packs/pack_storage.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:path/path.dart' as p;

/// Nguồn gói mẫu M0 (flutter test chạy với cwd = app/).
final sampleSourceDir = Directory(p.normalize(p.absolute('../sample_packs/n5_sample')));

class FixedClock implements Clock {
  FixedClock(this.value);
  DateTime value;

  @override
  DateTime now() => value;
}

/// Môi trường test: DB in-memory + thư mục tạm.
class TestEnv {
  TestEnv._(this.tmp, this.content, this.progress, this.storage, this.clock, this.importer);

  final Directory tmp;
  final ContentDatabase content;
  final ProgressDatabase progress;
  final PackStorage storage;
  final FixedClock clock;
  final PackImporter importer;

  factory TestEnv.create() {
    final tmp = Directory.systemTemp.createTempSync('jpstudy_test_');
    final storage = PackStorage(
      packsRoot: Directory(p.join(tmp.path, 'packs')),
      cacheDir: Directory(p.join(tmp.path, 'cache')),
    )..ensureDirs();
    final content = ContentDatabase(NativeDatabase.memory());
    final clock = FixedClock(DateTime.utc(2026, 11, 26, 12));
    return TestEnv._(
      tmp,
      content,
      ProgressDatabase(NativeDatabase.memory()),
      storage,
      clock,
      PackImporter(storage: storage, content: content, clock: clock),
    );
  }

  Future<void> dispose() async {
    await content.close();
    await progress.close();
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  }

  var _n = 0;

  /// Build gói mẫu thành file `.jpack` trong thư mục tạm. [mutate] sửa bản sao nguồn trước khi build.
  Future<File> buildSample({String? version, String? packId, void Function(Directory src)? mutate}) async {
    final src = Directory(p.join(tmp.path, 'src_${_n++}'));
    _copyDir(sampleSourceDir, src);
    if (version != null || packId != null) {
      final f = File(p.join(src.path, 'manifest.json'));
      final m = jsonDecode(f.readAsStringSync()) as Map<String, Object?>;
      if (version != null) m['version'] = version;
      if (packId != null) m['pack_id'] = packId;
      f.writeAsStringSync(jsonEncode(m));
    }
    mutate?.call(src);
    final res = await buildPack(src.path, p.join(tmp.path, 'dist_${_n++}'));
    return res.file;
  }

  /// Ghi một file zip tuỳ ý (để dựng gói hỏng).
  File writeZip(String name, Map<String, List<int>> entries) {
    final a = Archive();
    entries.forEach((k, v) => a.add(ArchiveFile.bytes(k, v)));
    return File(p.join(tmp.path, name))..writeAsBytesSync(ZipEncoder().encodeBytes(a));
  }

  /// Danh sách thư mục/tệp trong packs/ và cache/ (để kiểm "không còn rác").
  List<String> packsRootEntries() => storage.packsRoot.listSync().map((e) => p.basename(e.path)).toList()..sort();
  List<String> cacheEntries() => storage.cacheDir.listSync().map((e) => p.basename(e.path)).toList()..sort();
}

void _copyDir(Directory from, Directory to) {
  to.createSync(recursive: true);
  for (final e in from.listSync(recursive: true, followLinks: false)) {
    final rel = p.relative(e.path, from: from.path);
    if (e is Directory) {
      Directory(p.join(to.path, rel)).createSync(recursive: true);
    } else if (e is File) {
      File(p.join(to.path, rel))
        ..createSync(recursive: true)
        ..writeAsBytesSync(e.readAsBytesSync());
    }
  }
}

/// Sửa `data/<name>.json` (mảng hoặc object) bằng [edit].
void editJson(Directory src, String relPath, Object? Function(Object? json) edit) {
  final f = File(p.join(src.path, relPath));
  f.writeAsStringSync(jsonEncode(edit(jsonDecode(f.readAsStringSync()))));
}

/// Đọc toàn bộ entry của một file zip nhỏ (chỉ dùng trong test).
Map<String, List<int>> readZip(File f) {
  final out = <String, List<int>>{};
  for (final e in ZipDecoder().decodeBytes(f.readAsBytesSync())) {
    if (e.isFile) out[e.name] = e.readBytes()!;
  }
  return out;
}
