/// Lỗi định dạng công thức; [message] là tiếng Việt, hiển thị được cho người dùng.
class RecipeFormatException implements Exception {
  const RecipeFormatException(this.path, this.message);

  final String path;
  final String message;

  @override
  String toString() => 'Công thức không hợp lệ ($path): $message';
}
