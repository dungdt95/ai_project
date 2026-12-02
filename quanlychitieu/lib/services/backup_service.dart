import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:file_picker/file_picker.dart';
import '../data/database/app_database.dart';
import 'backup_restore.dart';

export 'backup_restore.dart' show RestoreResult;

class BackupService {
  static Future<void> exportBackup() async {
    final db = await AppDatabase().database;
    final backup = await BackupRestore.buildBackup(db);

    final dir = await getApplicationDocumentsDirectory();
    final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-').substring(0, 19);
    final file = File('${dir.path}/backup_$timestamp.json');
    await file.writeAsString(jsonEncode(backup));
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], text: 'Backup Quản lý Thu Chi'),
    );
  }

  /// Chọn file rồi khôi phục. Việc làm mới giao diện / lên lịch lại thông báo do nơi gọi
  /// thực hiện khi kết quả thành công.
  static Future<RestoreResult> importBackup() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    final path = picked.isEmpty ? null : picked.single.path;
    if (path == null) return const RestoreResult.cancelled();

    try {
      final content = await File(path).readAsString();
      final db = await AppDatabase().database;
      return await BackupRestore.restoreFromJson(db, content);
    } catch (e) {
      debugPrint('importBackup thất bại: ${e.runtimeType}');
      return const RestoreResult.fail('Không đọc được file. Dữ liệu hiện tại không bị thay đổi.');
    }
  }
}
