import 'dart:convert';

import 'package:file_picker/file_picker.dart';

/// File sao lưu người dùng vừa chọn; nội dung chỉ đọc khi cần (sau khi kiểm kích thước).
class PickedBackup {
  const PickedBackup({
    required this.name,
    required this.sizeBytes,
    required this.readText,
  });

  final String name;

  /// null nếu hệ thống không báo kích thước.
  final int? sizeBytes;
  final Future<String> Function() readText;
}

/// Chọn file sao lưu. Bọc `file_picker` sau interface để test không nạp plugin.
abstract class BackupFilePicker {
  /// null nếu người dùng huỷ.
  Future<PickedBackup?> pick();
}

class PluginBackupFilePicker implements BackupFilePicker {
  const PluginBackupFilePicker();

  @override
  Future<PickedBackup?> pick() async {
    final file = await FilePicker.pickFile(
      dialogTitle: 'Chọn file sao lưu Bếp Nhà AI',
    );
    if (file == null) return null;
    return PickedBackup(
      name: file.name,
      sizeBytes: await file.length(),
      readText: () async => utf8.decode(await file.readAsBytes()),
    );
  }
}
