import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../domain/logic/topic_validator.dart';
import '../domain/models/video_topic.dart';
import 'topic_repository.dart';

/// Lỗi cài gói có thông điệp tiếng Việt hiển thị được cho phụ huynh.
class PackException implements Exception {
  PackException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Cài / gỡ gói chủ đề (.kvpack / .zip) vào `<packsRoot>/<topicId>`.
class PackInstaller {
  PackInstaller(
    this.packsRoot, {
    this.maxUncompressedBytes = defaultMaxUncompressedBytes,
    this.maxEntries = defaultMaxEntries,
    this.runInIsolate = true,
  });

  static const defaultMaxUncompressedBytes = 200 * 1024 * 1024;
  static const defaultMaxEntries = 2000;
  static const _maxTopicJsonBytes = 1024 * 1024;

  final Directory packsRoot;
  final int maxUncompressedBytes;
  final int maxEntries;

  /// Giải nén ở isolate riêng để không treo UI (test có thể tắt).
  final bool runInIsolate;

  static bool isSafeTopicId(String id) => TopicValidator.isSafeTopicId(id);

  /// Chuẩn hoá đường dẫn trong zip; trả null nếu không an toàn (zip-slip).
  static String? safeEntryPath(String raw) {
    final path = raw.replaceAll(r'\', '/');
    if (path.isEmpty || path.startsWith('/') || path.contains('\u0000')) {
      return null;
    }
    if (RegExp(r'^[A-Za-z]:').hasMatch(path)) return null;
    final parts = path.split('/');
    if (parts.contains('..')) return null;
    final cleaned = parts.where((s) => s.isNotEmpty && s != '.').toList();
    if (cleaned.isEmpty) return null;
    return cleaned.join('/');
  }

  /// Q13: kiểm đuôi `.kvpack/.zip` và magic `PK\x03\x04`.
  static void checkPackFile(String path) {
    final ext = p.extension(path).toLowerCase();
    if (ext != '.kvpack' && ext != '.zip') {
      throw PackException('Vui lòng chọn file có đuôi .kvpack hoặc .zip.');
    }
    final file = File(path);
    if (!file.existsSync()) {
      throw PackException('Không tìm thấy file đã chọn.');
    }
    try {
      final raf = file.openSync();
      try {
        final head = raf.readSync(4);
        if (head.length < 4 ||
            head[0] != 0x50 ||
            head[1] != 0x4B ||
            head[2] != 0x03 ||
            head[3] != 0x04) {
          throw PackException('File không phải gói chủ đề hợp lệ.');
        }
      } finally {
        raf.closeSync();
      }
    } on FileSystemException {
      throw PackException('Không đọc được file đã chọn.');
    }
  }

  bool isInstalled(String topicId) =>
      isSafeTopicId(topicId) &&
      File(p.join(packsRoot.path, topicId, 'topic.json')).existsSync();

  /// Cài từ đường dẫn file (đọc theo luồng, không nạp cả file vào RAM).
  Future<VideoTopic> installFromFile(String path) async {
    checkPackFile(path);
    final root = packsRoot.path;
    final maxBytes = maxUncompressedBytes;
    final maxN = maxEntries;
    if (runInIsolate) {
      return Isolate.run(() => _installFromPath(path, root, maxBytes, maxN));
    }
    return _installFromPath(path, root, maxBytes, maxN);
  }

  /// Cài từ bytes (dùng cho test / nguồn nhỏ).
  Future<VideoTopic> install(Uint8List bytes) async {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes, throwOnError: true);
    } catch (_) {
      throw PackException('File không phải gói .kvpack/.zip hợp lệ.');
    }
    return _installArchive(
      archive,
      packsRoot.path,
      maxUncompressedBytes,
      maxEntries,
    );
  }

  /// Gỡ gói đã cài. Trả true nếu có thư mục bị xoá.
  Future<bool> uninstall(String topicId) async {
    if (!isSafeTopicId(topicId)) return false;
    final dir = Directory(p.join(packsRoot.path, topicId));
    if (!p.isWithin(packsRoot.path, dir.path)) return false;
    if (!await dir.exists()) return false;
    await dir.delete(recursive: true);
    return true;
  }

  Future<List<VideoTopic>> listInstalled() async {
    final scan = await scanPacks(packsRoot);
    return scan.topics..sort((a, b) => a.id.compareTo(b.id));
  }
}

String _fmtLimit(int bytes) =>
    bytes >= 1024 * 1024 ? '${bytes ~/ (1024 * 1024)} MB' : '$bytes byte';

VideoTopic _installFromPath(
  String path,
  String packsRoot,
  int maxBytes,
  int maxEntries,
) {
  InputFileStream? input;
  try {
    input = InputFileStream(path);
    final Archive archive;
    try {
      archive = ZipDecoder().decodeStream(input, throwOnError: true);
    } catch (_) {
      throw PackException('File không phải gói .kvpack/.zip hợp lệ.');
    }
    return _installArchive(archive, packsRoot, maxBytes, maxEntries);
  } on FileSystemException {
    throw PackException('Không đọc được file đã chọn.');
  } finally {
    input?.closeSync();
  }
}

VideoTopic _installArchive(
  Archive archive,
  String packsRootPath,
  int maxBytes,
  int maxEntries,
) {
  try {
    return _doInstall(archive, packsRootPath, maxBytes, maxEntries);
  } on PackException {
    rethrow;
  } on FileSystemException {
    throw PackException(
      'Không ghi được gói vào bộ nhớ. Hãy kiểm tra dung lượng trống.',
    );
  } on ArchiveException {
    throw PackException('Gói bị hỏng hoặc không giải nén được.');
  } catch (_) {
    throw PackException('Không cài được gói. File có thể bị hỏng.');
  }
}

VideoTopic _doInstall(
  Archive archive,
  String packsRootPath,
  int maxBytes,
  int maxEntries,
) {
  if (archive.length > maxEntries) {
    throw PackException('Gói có quá nhiều tệp (tối đa $maxEntries).');
  }

  // 1) Chuẩn hoá + kiểm tra đường dẫn và dung lượng khai báo.
  final entries = <String, ArchiveFile>{};
  var declared = 0;
  for (final f in archive) {
    final path = PackInstaller.safeEntryPath(f.name);
    if (path == null) {
      throw PackException('Gói chứa đường dẫn không an toàn: ${f.name}');
    }
    if (f.isSymbolicLink) {
      throw PackException('Gói chứa liên kết không được phép: ${f.name}');
    }
    if (!f.isFile) continue;
    if (path.startsWith('__MACOSX/') || path.split('/').last == '.DS_Store') {
      continue;
    }
    declared += f.size;
    if (declared > maxBytes) {
      throw PackException(
        'Gói quá lớn (giới hạn ${_fmtLimit(maxBytes)} sau khi giải nén).',
      );
    }
    entries[path] = f;
  }

  // 2) topic.json ở gốc hoặc trong đúng một thư mục bọc ngoài.
  var prefix = '';
  if (!entries.containsKey('topic.json')) {
    final roots = entries.keys.map((k) => k.split('/').first).toSet();
    if (roots.length == 1 && entries.containsKey('${roots.first}/topic.json')) {
      prefix = '${roots.first}/';
    } else {
      throw PackException('Gói không có file topic.json ở thư mục gốc.');
    }
  }

  // 3) Đọc + kiểm tra chủ đề.
  final jsonFile = entries['${prefix}topic.json'];
  if (jsonFile == null || jsonFile.size > PackInstaller._maxTopicJsonBytes) {
    throw PackException('topic.json không hợp lệ hoặc quá lớn.');
  }
  final VideoTopic topic;
  try {
    topic = VideoTopic.fromJson(
      jsonDecode(utf8.decode(jsonFile.content)),
      origin: TopicOrigin.pack,
    );
  } on FormatException catch (e) {
    throw PackException('topic.json không đọc được: ${e.message}');
  }
  if (!PackInstaller.isSafeTopicId(topic.id)) {
    throw PackException(
      'Mã chủ đề không hợp lệ: "${topic.id}" (chỉ gồm a-z, 0-9, _).',
    );
  }
  final available = <String>{
    for (final k in entries.keys)
      if (k.startsWith(prefix)) k.substring(prefix.length),
  };
  final errors = [
    ...TopicValidator.validate(topic),
    ...TopicValidator.validateFiles(topic, available),
  ];
  if (errors.isNotEmpty) {
    throw PackException(
      'Chủ đề có lỗi: ${errors.take(3).join('; ')}'
      '${errors.length > 3 ? ' (và ${errors.length - 3} lỗi khác)' : ''}',
    );
  }

  // 4) Giải nén theo luồng vào thư mục tạm cùng volume, rồi thay thế bản cũ.
  final root = Directory(packsRootPath);
  if (!root.existsSync()) root.createSync(recursive: true);
  final stamp = DateTime.now().microsecondsSinceEpoch;
  final tmp = Directory(p.join(packsRootPath, '.tmp_${topic.id}_$stamp'));
  final target = Directory(p.join(packsRootPath, topic.id));
  final backup = Directory(p.join(packsRootPath, '.old_${topic.id}_$stamp'));
  try {
    tmp.createSync(recursive: true);
    var written = 0;
    for (final e in entries.entries) {
      if (!e.key.startsWith(prefix)) continue;
      final rel = e.key.substring(prefix.length);
      final outPath = p.normalize(p.join(tmp.path, rel));
      if (!p.isWithin(tmp.path, outPath)) {
        throw PackException('Gói chứa đường dẫn không an toàn: ${e.key}');
      }
      Directory(p.dirname(outPath)).createSync(recursive: true);
      final out = OutputFileStream(outPath);
      try {
        e.value.writeContent(out);
      } finally {
        out.closeSync();
      }
      written += File(outPath).lengthSync();
      if (written > maxBytes) {
        throw PackException(
          'Gói quá lớn (giới hạn ${_fmtLimit(maxBytes)} sau khi giải nén).',
        );
      }
    }
    var hadOld = false;
    if (target.existsSync()) {
      target.renameSync(backup.path);
      hadOld = true;
    }
    try {
      tmp.renameSync(target.path);
    } catch (_) {
      if (hadOld) backup.renameSync(target.path);
      rethrow;
    }
    if (hadOld) {
      try {
        backup.deleteSync(recursive: true);
      } on FileSystemException {
        // Bản backup còn sót không ảnh hưởng; repository bỏ qua thư mục .old_*.
      }
    }
  } finally {
    if (tmp.existsSync()) {
      try {
        tmp.deleteSync(recursive: true);
      } on FileSystemException {
        // Dọn dẹp best-effort.
      }
    }
  }
  return VideoTopic.fromJson(
    jsonDecode(File(p.join(target.path, 'topic.json')).readAsStringSync()),
    origin: TopicOrigin.pack,
    baseDir: target.path,
  );
}
