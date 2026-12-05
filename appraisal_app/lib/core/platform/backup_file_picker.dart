import 'package:file_picker/file_picker.dart';

/// Chọn file sao lưu. Bọc `file_picker` để test không nạp plugin.
abstract class BackupFilePicker {
  /// Đường dẫn file đã chọn (bản chép trong bộ nhớ đệm), hoặc null nếu huỷ.
  Future<String?> pickBackupFile();
}

class PluginBackupFilePicker implements BackupFilePicker {
  const PluginBackupFilePicker();

  @override
  Future<String?> pickBackupFile() async {
    final file = await FilePicker.pickFile(
      dialogTitle: 'Chọn file sao lưu Giám Định AI',
    );
    return file?.path;
  }
}
