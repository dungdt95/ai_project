import 'dart:convert';
import 'dart:io';

import 'entry_path.dart';

/// Giao diện đọc file trong gói, để cùng một validator chạy trên thư mục nguồn,
/// thư mục đã giải nén (staging của app) hoặc dữ liệu trong bộ nhớ (test).
/// Mọi `path` là đường dẫn tương đối dùng `/`, vd `data/vocab.json`.
abstract class PackFileSystem {
  bool exists(String path);

  /// Đọc file văn bản UTF-8. Ném [FileSystemException]/[StateError] nếu không đọc được.
  String readString(String path);
}

/// Đọc từ một thư mục trên đĩa. Từ chối đường dẫn không an toàn (`..`, tuyệt đối).
class DirectoryPackFileSystem implements PackFileSystem {
  DirectoryPackFileSystem(this.root);

  final String root;

  File? _resolve(String path) {
    if (!isSafeEntryPath(path)) return null;
    return File('$root/$path');
  }

  @override
  bool exists(String path) => _resolve(path)?.existsSync() ?? false;

  @override
  String readString(String path) {
    final f = _resolve(path);
    if (f == null) throw StateError('Đường dẫn không an toàn: $path');
    var s = utf8.decode(f.readAsBytesSync());
    if (s.startsWith('﻿')) s = s.substring(1);
    return s;
  }
}

/// Hệ file trong bộ nhớ, dùng cho test.
class MapPackFileSystem implements PackFileSystem {
  MapPackFileSystem(this.files);

  final Map<String, String> files;

  @override
  bool exists(String path) => files.containsKey(path);

  @override
  String readString(String path) => files[path] ?? (throw StateError('Không có file: $path'));
}
