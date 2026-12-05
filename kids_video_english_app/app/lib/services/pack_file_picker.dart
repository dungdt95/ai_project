import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

/// Chọn file gói chủ đề; UI không gọi plugin trực tiếp (test thay bằng fake).
abstract class PackFilePicker {
  /// Trả về đường dẫn file đã chọn, hoặc null nếu người dùng hủy/không có path.
  Future<String?> pickPackFile();

  /// Xóa file tạm do bộ chọn tạo ra (best-effort, không ném lỗi).
  Future<void> clearTemporaryFiles();
}

/// Q13: `FileType.any` (lọc đuôi/magic do PackInstaller làm), không nạp nội dung vào RAM.
/// Android 10+ dùng SAF và chép về cache nên không cần quyền bộ nhớ.
class PluginPackFilePicker implements PackFilePicker {
  const PluginPackFilePicker();

  @override
  Future<String?> pickPackFile() async {
    final file = await FilePicker.pickFile(
      dialogTitle: 'Chọn file chủ đề (.kvpack/.zip)',
      type: FileType.any,
    );
    return file?.path;
  }

  @override
  Future<void> clearTemporaryFiles() async {
    try {
      await FilePicker.clearTemporaryFiles();
    } catch (e) {
      debugPrint('Không xóa được file tạm của bộ chọn file: $e');
    }
  }
}
