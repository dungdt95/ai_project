import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;

import '../progress_db/progress_database.dart';

/// Nơi giữ `ProgressDatabase` hiện hành và biết cách mở lại nó sau khi file bị thay (khôi phục sao lưu).
abstract interface class ProgressDbHost {
  ProgressDatabase get progress;

  /// File `progress.db` trên đĩa; null nếu DB không nằm trên file (test in-memory).
  File? get progressFile;

  /// Mở lại `ProgressDatabase` trên [progressFile] và đặt làm [progress] hiện hành.
  Future<void> reopenProgress();
}

/// Khôi phục sao lưu cố ý mở thêm một `ProgressDatabase` (DB tạm để kiểm tra, hoặc mở lại sau khi thay file) khi
/// bản cũ vừa đóng; drift cảnh báo "mở nhiều lần" ở bản debug dù không có race → tắt cảnh báo đúng lúc khởi tạo.
T createWithoutMultiDbWarning<T>(T Function() create) {
  final previous = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  try {
    return create();
  } finally {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = previous;
  }
}
