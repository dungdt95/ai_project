import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;

import 'entry_path.dart';

/// Giới hạn khi giải nén (khớp §4.2 kế hoạch).
const maxUncompressedBytes = 2 * 1024 * 1024 * 1024;
const maxEntries = 50000;

/// Lỗi đọc/giải nén/đóng gói file `.jpack`; [errors] là các dòng thông báo tiếng Việt.
class PackIoException implements Exception {
  PackIoException(this.errors);

  final List<String> errors;

  @override
  String toString() => errors.join('\n');
}

/// Bọc [OutputStream] đích và đếm số byte THỰC GHI RA; vượt [limit] thì ném ngay
/// (không tin `size` khai báo trong zip → chống zip bomb).
class _CountingOutputStream extends OutputStream {
  _CountingOutputStream(this._inner, this._limit, this._already) : super(byteOrder: _inner.byteOrder);

  final OutputStream _inner;
  final int _limit;
  final int _already;
  int written = 0;
  bool exceeded = false;

  void _add(int n) {
    written += n;
    if (_already + written > _limit) {
      exceeded = true;
      throw PackIoException(['Dung lượng giải nén thực tế vượt giới hạn ${_limit ~/ (1024 * 1024)} MB (nghi zip bomb)']);
    }
  }

  @override
  int get length => _inner.length;
  @override
  void open() => _inner.open();
  @override
  Future<void> close() => _inner.close();
  @override
  void closeSync() => _inner.closeSync();
  @override
  bool get isOpen => _inner.isOpen;
  @override
  void clear() => _inner.clear();
  @override
  void flush() => _inner.flush();
  @override
  void writeByte(int value) {
    _add(1);
    _inner.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    _add(length ?? bytes.length);
    _inner.writeBytes(bytes, length: length);
  }

  @override
  void writeRange(Uint8List bytes, int start, int end) {
    _add(end - start);
    _inner.writeRange(bytes, start, end);
  }

  @override
  void writeStream(InputStream stream) {
    _add(stream.length);
    _inner.writeStream(stream);
  }

  @override
  void writeBackReference(int distance, int count) {
    _add(count);
    _inner.writeBackReference(distance, count);
  }

  @override
  Uint8List subset(int start, [int? end]) => _inner.subset(start, end);
}

/// Giải nén [jpackPath] vào [dest] (streaming, không đọc cả file vào RAM), áp dụng các
/// quy tắc an toàn §4.2: chống zip-slip, từ chối symlink, giới hạn số entry và dung lượng
/// (kiểm theo khai báo TRƯỚC khi ghi, và đếm byte thực ghi trong lúc giải nén).
/// Trả về tổng số byte đã ghi. Ném [PackIoException] khi vi phạm.
int extractJpack(
  String jpackPath,
  String dest, {
  int maxBytes = maxUncompressedBytes,
  int maxEntryCount = maxEntries,
}) {
  final input = InputFileStream(jpackPath);
  try {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeStream(input, verify: true);
    } on PackIoException {
      rethrow;
    } catch (e) {
      throw PackIoException(['File gói không phải zip hợp lệ hoặc bị hỏng: $e']);
    }
    if (archive.length > maxEntryCount) {
      throw PackIoException(['Gói có ${archive.length} entry, vượt giới hạn $maxEntryCount']);
    }
    var declared = 0;
    for (final e in archive) {
      declared += e.size;
      if (declared > maxBytes) {
        throw PackIoException(['Dung lượng giải nén khai báo vượt giới hạn ${maxBytes ~/ (1024 * 1024)} MB']);
      }
    }
    final root = p.canonicalize(dest);
    var total = 0;
    for (final e in archive) {
      if (!isSafeEntryPath(e.name)) {
        throw PackIoException(['Entry không an toàn trong gói (zip-slip?): "${e.name}"']);
      }
      if (e.isSymbolicLink || isSymlinkMode(e.mode)) {
        throw PackIoException(['Gói chứa symlink, bị từ chối: "${e.name}"']);
      }
      final target = p.canonicalize(p.join(dest, e.name));
      if (target != root && !p.isWithin(root, target)) {
        throw PackIoException(['Entry thoát khỏi thư mục đích: "${e.name}"']);
      }
      if (e.isDirectory) {
        Directory(target).createSync(recursive: true);
        continue;
      }
      Directory(p.dirname(target)).createSync(recursive: true);
      final file = OutputFileStream(target);
      final counting = _CountingOutputStream(file, maxBytes, total);
      try {
        e.writeContent(counting);
      } on PackIoException {
        rethrow;
      } catch (err) {
        if (counting.exceeded) throw PackIoException(['Dung lượng giải nén thực tế vượt giới hạn ${maxBytes ~/ (1024 * 1024)} MB (nghi zip bomb)']);
        throw PackIoException(['Không giải nén được "${e.name}": $err']);
      } finally {
        file.closeSync();
      }
      total += counting.written;
    }
    return total;
  } finally {
    input.closeSync();
  }
}

/// Đọc riêng entry `manifest.json` trong gói (không giải nén phần còn lại).
/// Từ chối nếu manifest.json lớn bất thường (> 1 MB).
Map<String, Object?> readJpackManifest(String jpackPath) {
  final input = InputFileStream(jpackPath);
  try {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeStream(input);
    } catch (e) {
      throw PackIoException(['$jpackPath: không phải zip hợp lệ hoặc bị hỏng: $e']);
    }
    final entry = archive.findFile('manifest.json');
    if (entry == null) throw PackIoException(['$jpackPath: thiếu manifest.json']);
    if (entry.size > 1024 * 1024) throw PackIoException(['$jpackPath: manifest.json quá lớn']);
    final bytes = entry.readBytes();
    if (bytes == null) throw PackIoException(['$jpackPath: không đọc được manifest.json']);
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(bytes));
    } on FormatException catch (e) {
      throw PackIoException(['$jpackPath: manifest.json không phải JSON hợp lệ: ${e.message}']);
    }
    if (json is! Map<String, Object?>) throw PackIoException(['$jpackPath: manifest.json không phải object']);
    return json;
  } finally {
    input.closeSync();
  }
}
