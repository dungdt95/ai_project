import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;

import '../../data/backup/backup_meta.dart';

/// Xuất/nhập file `.jpbackup` cục bộ. Đặt sau interface để test không cần hộp thoại hệ thống.
abstract interface class BackupFileIo {
  /// Cho người dùng chọn nơi lưu [file]; trả `true` nếu đã lưu, `false` nếu huỷ.
  Future<bool> save(File file, String fileName);

  /// Cho người dùng chọn một file `.jpbackup`; null nếu huỷ.
  Future<File?> pick();
}

/// Bản thật dùng `file_picker`.
///
/// Xuất: `FilePicker.saveFile` mở hộp thoại tạo tài liệu của hệ thống (Storage Access Framework,
/// ACTION_CREATE_DOCUMENT) — chạy được trên Android 7–15 mà KHÔNG cần quyền lưu trữ, người dùng tự chọn
/// Downloads/Drive/thẻ nhớ. Không dùng share sheet để khỏi thêm package `share_plus`.
/// Nhập: `FilePicker.pickFile` (SAF, file được sao vào cache rồi đọc bằng path).
class FilePickerBackupIo implements BackupFileIo {
  const FilePickerBackupIo();

  @override
  Future<bool> save(File file, String fileName) async {
    // file_picker v13 yêu cầu truyền bytes; bản sao lưu chỉ cỡ vài MB nên đọc cả vào RAM là chấp nhận được.
    final uri = await FilePicker.saveFile(
      fileName: fileName,
      bytes: await file.readAsBytes(),
      mimeType: 'application/zip',
      dialogTitle: 'Lưu bản sao lưu JP Study',
    );
    return uri != null;
  }

  @override
  Future<File?> pick() async {
    final picked = await FilePicker.pickFile(type: FileType.any);
    final path = picked?.path;
    if (path == null) return null;
    if (p.extension(path).toLowerCase() != '.jpbackup') {
      throw const BackupException('Tệp đã chọn không phải bản sao lưu. Hãy chọn tệp có đuôi .jpbackup.');
    }
    return File(path);
  }
}
