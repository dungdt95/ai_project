/// Lỗi/cảnh báo dữ liệu gói: `<file> <jsonPath>: <lý do>`.
class PackValidationError implements Exception {
  const PackValidationError(this.file, this.jsonPath, this.message);

  /// Đường dẫn trong gói, vd `data/vocab.json`.
  final String file;

  /// Vị trí trong JSON, vd `[12].audio_ref` hoặc `questions[3].options`.
  final String jsonPath;
  final String message;

  @override
  String toString() => jsonPath.isEmpty ? '$file: $message' : '$file $jsonPath: $message';
}

/// Nơi gom lỗi khi đọc/kiểm gói. `throwOnFirst` dùng cho `fromJson` gọi trực tiếp.
class ErrorSink {
  ErrorSink({this.throwOnFirst = false});

  final bool throwOnFirst;
  final List<PackValidationError> errors = [];
  final List<PackValidationError> warnings = [];

  void error(String file, String jsonPath, String message) {
    final e = PackValidationError(file, jsonPath, message);
    if (throwOnFirst) throw e;
    errors.add(e);
  }

  void warn(String file, String jsonPath, String message) {
    warnings.add(PackValidationError(file, jsonPath, message));
  }
}
