import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;

import 'pack_source.dart';

/// Hàm chọn file, trả về đường dẫn hoặc null nếu người dùng huỷ. Inject để test không cần UI.
typedef PickPath = Future<String?> Function();

Future<String?> pickJpackWithFilePicker() async {
  // Android không biết MIME của .jpack nên dùng FileType.any rồi tự kiểm đuôi.
  final file = await FilePicker.pickFile(type: FileType.any);
  return file?.path;
}

/// Nạp gói từ file người dùng chọn. `list()` mở hộp thoại chọn file và trả về đúng 1 gói (hoặc rỗng).
class LocalFilePackSource implements PackSource {
  LocalFilePackSource({PickPath? pick}) : _pick = pick ?? pickJpackWithFilePicker;

  final PickPath _pick;

  @override
  Future<List<RemotePack>> list() async {
    final path = await _pick();
    if (path == null) return const [];
    final f = File(path);
    if (p.extension(path).toLowerCase() != '.jpack') {
      throw const PackSourceException('Tệp đã chọn không phải gói .jpack. Hãy chọn tệp có đuôi .jpack.');
    }
    if (!f.existsSync()) throw const PackSourceException('Không đọc được tệp đã chọn (tệp không tồn tại).');
    return [RemotePack(id: path, name: p.basename(path), size: f.lengthSync(), modifiedTime: f.lastModifiedSync().toUtc())];
  }

  /// Tệp cục bộ đã nằm sẵn trên máy → trả về nguyên tệp (không sao chép).
  @override
  Future<File> download(RemotePack pack, {ProgressCallback? onProgress, CancelToken? cancel}) async {
    final f = File(pack.id);
    onProgress?.call(pack.size ?? 0, pack.size);
    return f;
  }
}
