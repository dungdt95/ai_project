import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;

import '../core/utils/isolate_utils.dart';

/// Tên các thành phần trong file sao lưu (PLAN §6 M4).
const String backupManifestName = 'manifest.json';
const String backupDbName = 'appraisal.db';
const String backupItemsPrefix = 'items/';

const String backupCorruptMessage =
    'Tệp này không phải bản sao lưu hợp lệ hoặc đã bị hỏng.';
const String backupUnsafeMessage =
    'Bản sao lưu chứa đường dẫn không an toàn nên đã bị từ chối.';

/// Giới hạn chống "zip bomb": tổng dung lượng giải nén và cỡ manifest.
const int backupMaxTotalBytes = 4 * 1024 * 1024 * 1024;
const int _maxManifestBytes = 64 * 1024;

/// Chống zip bomb: entry giải nén > 50 MB mà tỉ lệ giải nén/nén > 200 bị từ chối.
const int _ratioCheckMinBytes = 50 * 1024 * 1024;
const int _maxCompressionRatio = 200;

/// Tên entry hợp lệ trong zip sao lưu: chỉ `manifest.json`, `appraisal.db` hoặc
/// `items/...`; không tuyệt đối, không `..`, không `\`, không ký tự điều khiển.
/// Thuần để test zip slip.
bool isSafeBackupEntryName(String name, {bool isDirectory = false}) {
  if (name.isEmpty || name.contains('\\') || name.contains('\u0000')) {
    return false;
  }
  if (name.startsWith('/') || RegExp(r'^[A-Za-z]:').hasMatch(name)) {
    return false;
  }
  if (name.codeUnits.any((c) => c < 0x20)) return false;
  final trimmed = isDirectory && name.endsWith('/')
      ? name.substring(0, name.length - 1)
      : name;
  final segments = trimmed.split('/');
  if (segments.any((s) => s.isEmpty || s == '.' || s == '..')) return false;
  if (name == backupManifestName || name == backupDbName) return !isDirectory;
  if (segments.first != 'items') return false;
  // `items` đứng một mình chỉ hợp lệ khi là thư mục.
  return segments.length > 1 || isDirectory;
}

/// Kết quả kiểm tra zip (chỉ chứa kiểu gửi được qua isolate).
class ZipInspection {
  const ZipInspection({
    this.error,
    this.manifestText,
    this.photoFiles = 0,
    this.totalBytes = 0,
  });

  /// Khác null = không dùng được; là thông báo tiếng Việt.
  final String? error;
  final String? manifestText;
  final int photoFiles;

  /// Tổng dung lượng sau giải nén (để kiểm tra dung lượng trống).
  final int totalBytes;
}

class _InspectJob {
  const _InspectJob(this.zipPath);

  final String zipPath;
}

class _ExtractJob {
  const _ExtractJob(this.zipPath, this.destDir, this.progress);

  final String zipPath;
  final String destDir;
  final SendPort? progress;
}

class _ZipJob {
  const _ZipJob({
    required this.zipPath,
    required this.manifestText,
    required this.dbFile,
    required this.itemsDir,
    required this.progress,
  });

  final String zipPath;
  final String manifestText;
  final String dbFile;
  final String itemsDir;
  final SendPort? progress;
}

/// Đọc danh mục zip (không giải nén nội dung), kiểm tra tên entry, kích thước và
/// lấy `manifest.json`. Chạy trong isolate.
Future<ZipInspection> inspectBackupZip(String zipPath) =>
    runIsolated(_inspect, _InspectJob(zipPath));

ZipInspection _inspect(_InspectJob job) {
  InputFileStream? input;
  try {
    input = InputFileStream(job.zipPath);
    final archive = ZipDecoder().decodeStream(input, verify: true);
    var total = 0;
    var photos = 0;
    ArchiveFile? manifest;
    var hasDb = false;
    for (final f in archive) {
      if (f.isSymbolicLink ||
          !isSafeBackupEntryName(f.name, isDirectory: !f.isFile)) {
        return const ZipInspection(error: backupUnsafeMessage);
      }
      if (!f.isFile) continue;
      total += f.size;
      if (total > backupMaxTotalBytes) {
        return const ZipInspection(error: backupCorruptMessage);
      }
      if (f.size > _ratioCheckMinBytes) {
        final packed = f.rawContent?.length ?? 0;
        if (packed <= 0 || f.size / packed > _maxCompressionRatio) {
          return const ZipInspection(error: backupCorruptMessage);
        }
      }
      if (f.name == backupManifestName) {
        if (manifest != null || f.size > _maxManifestBytes) {
          return const ZipInspection(error: backupCorruptMessage);
        }
        manifest = f;
      } else if (f.name == backupDbName) {
        if (hasDb) return const ZipInspection(error: backupCorruptMessage);
        hasDb = true;
      } else {
        photos++;
      }
    }
    if (manifest == null) {
      return const ZipInspection(
        error:
            'Thiếu manifest.json: đây không phải bản sao lưu của Giám Định AI.',
      );
    }
    if (!hasDb) {
      return const ZipInspection(
        error: 'Bản sao lưu thiếu cơ sở dữ liệu (appraisal.db).',
      );
    }
    final bytes = manifest.readBytes();
    if (bytes == null) return const ZipInspection(error: backupCorruptMessage);
    return ZipInspection(
      manifestText: utf8.decode(bytes),
      photoFiles: photos,
      totalBytes: total,
    );
  } on Object {
    return const ZipInspection(error: backupCorruptMessage);
  } finally {
    input?.closeSync();
  }
}

/// Giải nén `appraisal.db` và `items/**` vào [destDir]; trả null nếu xong, hoặc
/// thông báo lỗi tiếng Việt. Mỗi đường dẫn ghi ra được kiểm tra nằm trong [destDir].
Future<String?> extractBackupZip(
  String zipPath,
  String destDir, {
  void Function(double fraction)? onProgress,
}) async {
  final port = ReceivePort();
  final sub = port.listen((m) {
    if (m is double) onProgress?.call(m);
  });
  try {
    final job = _ExtractJob(zipPath, destDir, port.sendPort);
    return await runIsolated(_extract, job);
  } finally {
    await sub.cancel();
    port.close();
  }
}

String? _extract(_ExtractJob job) {
  InputFileStream? input;
  try {
    input = InputFileStream(job.zipPath);
    final archive = ZipDecoder().decodeStream(input, verify: true);
    final files = [
      for (final f in archive)
        if (f.isFile && f.name != backupManifestName) f,
    ];
    var done = 0;
    for (final f in files) {
      if (f.isSymbolicLink || !isSafeBackupEntryName(f.name)) {
        return backupUnsafeMessage;
      }
      final target = p.normalize(p.join(job.destDir, f.name));
      if (!p.isWithin(job.destDir, target)) return backupUnsafeMessage;
      Directory(p.dirname(target)).createSync(recursive: true);
      final out = OutputFileStream(target);
      try {
        f.writeContent(out);
      } finally {
        out.closeSync();
      }
      done++;
      job.progress?.send(done / files.length);
    }
    return null;
  } on Object {
    return backupCorruptMessage;
  } finally {
    input?.closeSync();
  }
}

/// Nén `manifest.json`, [dbFile] và mọi file trong [itemsDir] thành [zipPath].
/// Trả null nếu xong, hoặc thông báo lỗi. Ảnh JPEG chỉ lưu (không nén lại).
Future<String?> writeBackupZip({
  required String zipPath,
  required String manifestText,
  required String dbFile,
  required String itemsDir,
  void Function(double fraction)? onProgress,
}) async {
  final port = ReceivePort();
  final sub = port.listen((m) {
    if (m is double) onProgress?.call(m);
  });
  try {
    final job = _ZipJob(
      zipPath: zipPath,
      manifestText: manifestText,
      dbFile: dbFile,
      itemsDir: itemsDir,
      progress: port.sendPort,
    );
    return await runIsolated(_write, job);
  } finally {
    await sub.cancel();
    port.close();
  }
}

Future<String?> _write(_ZipJob job) async {
  final encoder = ZipFileEncoder();
  var opened = false;
  try {
    final dir = Directory(job.itemsDir);
    final photos = dir.existsSync()
        ? [
            for (final e in dir.listSync(recursive: true, followLinks: false))
              if (e is File) e,
          ]
        : <File>[];
    encoder.create(job.zipPath);
    opened = true;
    encoder.addArchiveFile(
      ArchiveFile.string(backupManifestName, job.manifestText),
    );
    await encoder.addFile(File(job.dbFile), backupDbName, 6);
    var done = 0;
    for (final f in photos) {
      final rel = p.relative(f.path, from: job.itemsDir);
      final name = '$backupItemsPrefix${p.posix.joinAll(p.split(rel))}';
      await encoder.addFile(f, name, ZipFileEncoder.store);
      done++;
      job.progress?.send(done / photos.length);
    }
    await encoder.close();
    opened = false;
    return null;
  } on Object {
    if (opened) {
      try {
        await encoder.close();
      } on Object {
        // bỏ qua: file dở sẽ bị xoá ngay dưới đây
      }
    }
    try {
      File(job.zipPath).deleteSync();
    } on Object {
      // không xoá được file dở: bỏ qua
    }
    return 'Không nén được dữ liệu. Hãy kiểm tra dung lượng trống rồi thử lại.';
  }
}
