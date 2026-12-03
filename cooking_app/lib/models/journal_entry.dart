/// Một lần nấu trong Nhật ký bếp (dòng của bảng `cooking_logs`).
class JournalEntry {
  const JournalEntry({
    required this.id,
    required this.recipeId,
    required this.cookedAtMs,
    required this.servings,
    this.photoPath,
    this.rating,
    this.note = '',
    this.aiFeedback,
  });

  static const int maxNoteLength = 1000;

  final int id;
  final String recipeId;
  final int cookedAtMs;
  final int servings;

  /// Đường dẫn tương đối trong thư mục app (`journal/<id>.jpg`), không phải ảnh tạm.
  final String? photoPath;

  /// 1–5 sao; null = chưa chấm.
  final int? rating;
  final String note;
  final String? aiFeedback;

  /// Có gì ngoài ngày nấu (ảnh / sao / ghi chú / nhận xét AI) hay không.
  bool get hasDetails =>
      photoPath != null ||
      rating != null ||
      note.trim().isNotEmpty ||
      (aiFeedback?.trim().isNotEmpty ?? false);

  /// Dòng sai kiểu → null (bỏ qua dòng, không làm lỗi cả danh sách).
  static JournalEntry? fromRow(Map<String, Object?> row) {
    final id = row['id'];
    final recipeId = row['recipe_id'];
    final cooked = row['cooked_at_ms'];
    final servings = row['servings'];
    if (id is! int || recipeId is! String || cooked is! int) return null;
    final rating = row['rating'];
    final note = row['note'];
    final photo = row['photo_path'];
    final feedback = row['ai_feedback'];
    return JournalEntry(
      id: id,
      recipeId: recipeId,
      cookedAtMs: cooked,
      servings: servings is int ? servings : 0,
      photoPath: photo is String && photo.isNotEmpty ? photo : null,
      rating: rating is int && rating >= 1 && rating <= 5 ? rating : null,
      note: note is String ? note : '',
      aiFeedback: feedback is String && feedback.trim().isNotEmpty
          ? feedback
          : null,
    );
  }
}
