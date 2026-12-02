import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:crypto/crypto.dart';
import 'package:jpack_core/jpack_core.dart';
import 'package:jpack_core/jpack_io.dart';
import 'package:path/path.dart' as p;

import 'jpack_zip.dart';

const _usage = '''
jpack_builder — đóng gói và kiểm tra gói .jpack

Cách dùng:
  jpack_builder validate <src>             Kiểm thư mục nguồn, thư mục đã giải nén hoặc file .jpack
  jpack_builder build <src> --out <dir>    Kiểm rồi đóng gói thành <dir>/<pack_id>_v<version>.jpack
  jpack_builder catalog <dir>              Quét *.jpack trong <dir> và ghi <dir>/catalog.json

Mã thoát: 0 = OK, 1 = dữ liệu/gói có lỗi, 64 = sai cách dùng.''';

/// Chạy CLI; trả mã thoát. [out]/[err] để test bắt đầu ra.
Future<int> runCli(List<String> args, {StringSink? out, StringSink? err}) async {
  final o = out ?? stdout;
  final e = err ?? stderr;
  final parser = ArgParser();
  parser.addCommand('validate');
  parser.addCommand('catalog');
  parser.addCommand('build').addOption('out', abbr: 'o', help: 'Thư mục xuất file .jpack');

  ArgResults r;
  try {
    r = parser.parse(args);
  } on FormatException catch (ex) {
    e.writeln('Sai cách dùng: ${ex.message}\n$_usage');
    return 64;
  }
  final cmd = r.command;
  if (cmd == null || cmd.rest.length != 1) {
    e.writeln(cmd == null ? _usage : 'Lệnh "${cmd.name}" cần đúng 1 đường dẫn.\n$_usage');
    return 64;
  }
  final path = cmd.rest.single;
  try {
    switch (cmd.name) {
      case 'validate':
        return await _validate(path, o, e);
      case 'build':
        final outDir = cmd['out'] as String?;
        if (outDir == null) {
          e.writeln('Thiếu --out <dir>.\n$_usage');
          return 64;
        }
        return await _build(path, outDir, o, e);
      default:
        return await _catalog(path, o, e);
    }
  } on PackBuildException catch (ex) {
    e.writeln('LỖI: ${ex.errors.join('\nLỖI: ')}');
    return 1;
  } on FileSystemException catch (ex) {
    e.writeln('LỖI: không đọc/ghi được ${ex.path ?? ''}: ${ex.message}');
    return 1;
  }
}

void _printIssues(ValidationResult r, StringSink o, StringSink e) {
  for (final w in r.warnings) {
    o.writeln('CẢNH BÁO: $w');
  }
  for (final x in r.errors) {
    e.writeln('LỖI: $x');
  }
}

Future<int> _validate(String path, StringSink o, StringSink e) async {
  Directory? temp;
  var dir = path;
  var requireCounts = false;
  if (FileSystemEntity.isFileSync(path)) {
    temp = Directory.systemTemp.createTempSync('jpack_validate_');
    extractJpack(path, temp.path);
    dir = temp.path;
    requireCounts = true; // file đã build phải có counts khớp
  } else if (!Directory(path).existsSync()) {
    e.writeln('LỖI: không tìm thấy $path');
    return 1;
  }
  try {
    final r = validatePack(DirectoryPackFileSystem(dir), requireCounts: requireCounts);
    _printIssues(r, o, e);
    if (!r.ok) {
      e.writeln('Kết quả: ${r.errors.length} lỗi, ${r.warnings.length} cảnh báo.');
      return 1;
    }
    final c = r.content!.counts;
    o.writeln('OK: ${r.content!.manifest.packId} v${r.content!.manifest.version} — '
        '${c.lessons} bài, ${c.vocabs} từ, ${c.kanjis} kanji, ${c.grammars} ngữ pháp, '
        '${c.exams} đề, ${c.questions} câu hỏi, ${c.mediaFiles} file media '
        '(${r.warnings.length} cảnh báo).');
    return 0;
  } finally {
    temp?.deleteSync(recursive: true);
  }
}

Future<int> _build(String src, String outDir, StringSink o, StringSink e) async {
  if (!Directory(src).existsSync()) {
    e.writeln('LỖI: không tìm thấy thư mục nguồn $src');
    return 1;
  }
  final res = await buildPack(src, outDir);
  for (final w in res.warnings) {
    o.writeln('CẢNH BÁO: $w');
  }
  final size = res.file.lengthSync();
  o.writeln('Đã tạo ${res.file.path} (${(size / 1024 / 1024).toStringAsFixed(2)} MB, $size byte)');
  final c = res.content.counts;
  o.writeln('counts: ${jsonEncode(c.toJson())}');
  return 0;
}

Future<int> _catalog(String dirPath, StringSink o, StringSink e) async {
  final dir = Directory(dirPath);
  if (!dir.existsSync()) {
    e.writeln('LỖI: không tìm thấy thư mục $dirPath');
    return 1;
  }
  final files = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.jpack')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  final packs = <Map<String, Object?>>[];
  var failed = 0;
  for (final f in files) {
    final file = p.basename(f.path);
    final sink = ErrorSink();
    final json = readJpackManifest(f.path);
    final m = PackManifest.fromJson(json, file: '$file!manifest.json', sink: sink);
    if (sink.errors.isNotEmpty) {
      failed++;
      for (final x in sink.errors) {
        e.writeln('LỖI: $x');
      }
      continue;
    }
    final md5sum = (await md5.bind(f.openRead()).first).toString();
    packs.add({
      'file': file,
      'pack_id': m.packId,
      'name': m.name,
      'version': m.version,
      'pack_type': m.packType,
      'jlpt_level': m.jlptLevel,
      'description': m.description,
      'size_bytes': f.lengthSync(),
      'md5': md5sum,
      if (m.counts != null) 'counts': m.counts!.toJson(),
    });
  }
  final catalog = {
    'schema_version': 1,
    'generated_at': DateTime.now().toUtc().toIso8601String(),
    'packs': packs,
  };
  File(p.join(dirPath, 'catalog.json')).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(catalog));
  o.writeln('Đã ghi ${p.join(dirPath, 'catalog.json')} (${packs.length} gói).');
  return failed == 0 ? 0 : 1;
}
