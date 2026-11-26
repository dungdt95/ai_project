import 'dart:io';

/// Một gói có thể tải/cài từ nguồn nào đó (Drive, file cục bộ, bản giả khi test).
class RemotePack {
  const RemotePack({required this.id, required this.name, this.size, this.md5, this.modifiedTime});

  /// Drive: file id. Local: đường dẫn file.
  final String id;
  final String name;
  final int? size;
  final String? md5;
  final DateTime? modifiedTime;

  /// Tách `<pack_id>_v<version>.jpack` từ tên file (null nếu tên không đúng mẫu).
  ({String packId, String version})? get parsedName {
    final m = RegExp(r'^([a-z0-9][a-z0-9_]*)_v(\d+\.\d+\.\d+[0-9A-Za-z.+-]*)\.jpack$').firstMatch(name);
    if (m == null) return null;
    return (packId: m.group(1)!, version: m.group(2)!);
  }
}

/// Cho phép huỷ một thao tác dài (tải file).
class CancelToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

/// Người dùng/nguồn huỷ thao tác (không phải lỗi).
class OperationCancelled implements Exception {
  const OperationCancelled();
  @override
  String toString() => 'Đã huỷ.';
}

/// Lỗi nguồn gói với thông báo tiếng Việt hiển thị trực tiếp cho người dùng.
class PackSourceException implements Exception {
  const PackSourceException(this.message);
  final String message;
  @override
  String toString() => message;
}

typedef ProgressCallback = void Function(int received, int? total);

/// Nguồn gói (DEV_RULES §2.5). `list()` liệt kê, `download()` trả về file tạm để importer cài.
abstract interface class PackSource {
  Future<List<RemotePack>> list();

  /// Tải gói [pack] về file tạm trong thư mục cache. Ném [OperationCancelled] nếu bị huỷ
  /// (file dở dang được xoá).
  Future<File> download(RemotePack pack, {ProgressCallback? onProgress, CancelToken? cancel});
}
