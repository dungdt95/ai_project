import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:jpack_core/jpack_core.dart';
import 'package:jpack_core/jpack_io.dart';
import 'package:path/path.dart' as p;

const dataFileNames = ['lessons', 'vocab', 'kanji', 'grammar', 'exams', 'questions'];

/// Tên cũ của lỗi đóng gói/giải nén; nay dùng chung với app qua `jpack_core/jpack_io.dart`.
typedef PackBuildException = PackIoException;

class BuildResult {
  BuildResult(this.file, this.content, this.warnings);

  final File file;
  final PackContent content;
  final List<String> warnings;
}

/// Đóng gói thư mục nguồn [src] thành `<out>/<pack_id>_v<version>.jpack`.
/// Ném [PackBuildException] nếu nguồn không hợp lệ hoặc gói vừa tạo không qua kiểm tra lại.
/// Không sửa file nguồn: `counts` chỉ được ghi vào manifest bên trong gói.
Future<BuildResult> buildPack(String src, String out) async {
  final fs = DirectoryPackFileSystem(src);
  final result = validatePack(fs);
  if (!result.ok) throw PackBuildException([for (final e in result.errors) e.toString()]);
  final content = result.content!;
  final warnings = [for (final w in result.warnings) w.toString()];

  final manifestMap = jsonDecode(fs.readString('manifest.json')) as Map<String, Object?>;
  manifestMap['counts'] = content.counts.toJson();
  final manifestBytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(manifestMap));

  Directory(out).createSync(recursive: true);
  final name = '${content.manifest.packId}_v${content.manifest.version}.jpack';
  final finalFile = File(p.join(out, name));
  final tmp = File('${finalFile.path}.tmp');
  if (tmp.existsSync()) tmp.deleteSync();

  final enc = ZipFileEncoder();
  enc.create(tmp.path, level: ZipFileEncoder.gzip);
  try {
    enc.addArchiveFile(ArchiveFile.bytes('manifest.json', manifestBytes));
    for (final n in dataFileNames) {
      final rel = 'data/$n.json';
      if (fs.exists(rel)) await enc.addFile(File(p.join(src, 'data', '$n.json')), rel);
    }
    for (final ref in content.mediaRefs) {
      // Media (mp3/ảnh) đã nén sẵn → STORE.
      await enc.addFile(File(p.join(src, ref)), ref, ZipFileEncoder.store);
    }
    warnings.addAll(_unreferencedMedia(src, content.mediaRefs.toSet()));
  } catch (_) {
    try {
      await enc.close();
    } catch (_) {}
    if (tmp.existsSync()) tmp.deleteSync();
    rethrow;
  }
  await enc.close();

  // Kiểm tra lại chính file vừa tạo (giải nén vào thư mục tạm rồi validate).
  final check = Directory.systemTemp.createTempSync('jpack_verify_');
  try {
    extractJpack(tmp.path, check.path);
    final again = validatePack(DirectoryPackFileSystem(check.path), requireCounts: true);
    if (!again.ok) {
      throw PackBuildException(['Gói vừa tạo không qua kiểm tra lại:', for (final e in again.errors) e.toString()]);
    }
  } catch (_) {
    if (tmp.existsSync()) tmp.deleteSync();
    rethrow;
  } finally {
    check.deleteSync(recursive: true);
  }
  if (finalFile.existsSync()) finalFile.deleteSync();
  tmp.renameSync(finalFile.path);
  return BuildResult(finalFile, content, warnings);
}

List<String> _unreferencedMedia(String src, Set<String> referenced) {
  final dir = Directory(p.join(src, 'media'));
  if (!dir.existsSync()) return const [];
  final out = <String>[];
  for (final e in dir.listSync(recursive: true, followLinks: false)) {
    if (e is! File) continue;
    final rel = p.relative(e.path, from: src).replaceAll(r'\', '/');
    if (!referenced.contains(rel)) out.add('$rel: file media không được tham chiếu, không đưa vào gói');
  }
  out.sort();
  return out;
}

