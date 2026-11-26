import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:jpack_core/jpack_core.dart';
import 'package:path/path.dart' as p;

const dataFileNames = ['lessons', 'vocab', 'kanji', 'grammar', 'exams', 'questions'];

/// Giới hạn khi giải nén (khớp §4.2 kế hoạch).
const maxUncompressedBytes = 2 * 1024 * 1024 * 1024;
const maxEntries = 50000;

class PackBuildException implements Exception {
  PackBuildException(this.errors);

  final List<String> errors;

  @override
  String toString() => errors.join('\n');
}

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

/// Giải nén [jpackPath] vào [dest] (streaming, không đọc cả file vào RAM), áp dụng các
/// quy tắc an toàn §4.2: chống zip-slip, từ chối symlink, giới hạn số entry và dung lượng.
void extractJpack(String jpackPath, String dest) {
  final input = InputFileStream(jpackPath);
  try {
    final archive = ZipDecoder().decodeStream(input, verify: true);
    if (archive.length > maxEntries) {
      throw PackBuildException(['Gói có ${archive.length} entry, vượt giới hạn $maxEntries']);
    }
    var total = 0;
    for (final e in archive) {
      total += e.size;
      if (total > maxUncompressedBytes) {
        throw PackBuildException(['Dung lượng giải nén vượt giới hạn ${maxUncompressedBytes ~/ (1024 * 1024)} MB']);
      }
    }
    final root = p.canonicalize(dest);
    for (final e in archive) {
      if (!isSafeEntryPath(e.name)) {
        throw PackBuildException(['Entry không an toàn trong gói (zip-slip?): "${e.name}"']);
      }
      if (e.isSymbolicLink || isSymlinkMode(e.mode)) {
        throw PackBuildException(['Gói chứa symlink, bị từ chối: "${e.name}"']);
      }
      final target = p.canonicalize(p.join(dest, e.name));
      if (target != root && !p.isWithin(root, target)) {
        throw PackBuildException(['Entry thoát khỏi thư mục đích: "${e.name}"']);
      }
      if (e.isDirectory) {
        Directory(target).createSync(recursive: true);
        continue;
      }
      Directory(p.dirname(target)).createSync(recursive: true);
      final out = OutputFileStream(target);
      try {
        e.writeContent(out);
      } finally {
        out.closeSync();
      }
    }
  } finally {
    input.closeSync();
  }
}

/// Đọc riêng entry `manifest.json` trong gói (không giải nén phần còn lại).
Map<String, Object?> readJpackManifest(String jpackPath) {
  final input = InputFileStream(jpackPath);
  try {
    final archive = ZipDecoder().decodeStream(input);
    final entry = archive.findFile('manifest.json');
    final bytes = entry?.readBytes();
    if (bytes == null) throw PackBuildException(['$jpackPath: thiếu manifest.json']);
    final json = jsonDecode(utf8.decode(bytes));
    if (json is! Map<String, Object?>) throw PackBuildException(['$jpackPath: manifest.json không phải object']);
    return json;
  } finally {
    input.closeSync();
  }
}
