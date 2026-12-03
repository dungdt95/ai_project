import 'dart:convert';

/// Hồ sơ riêng của từng bộ truyện (lưu dạng JSON trong cột `books.ai_context`).
///
/// Mỗi bộ truyện có một `StoryBible` hoàn toàn độc lập để tránh lẫn lộn
/// nhân vật, bối cảnh, dàn ý giữa các bộ truyện khác nhau.
class StoryBible {
  const StoryBible({
    this.idea = '',
    this.setting = '',
    this.characters = '',
    this.outline = '',
    this.summary = '',
  });

  /// Giải mã từ cột `books.ai_context` (hỗ trợ cả JSON lẫn văn bản thuần).
  factory StoryBible.parse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const StoryBible();
    if (trimmed.startsWith('{')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map<String, Object?>) {
          return StoryBible(
            idea: (decoded['idea'] as String?) ?? '',
            setting: (decoded['setting'] as String?) ?? '',
            characters: (decoded['characters'] as String?) ?? '',
            outline: (decoded['outline'] as String?) ?? '',
            summary: (decoded['summary'] as String?) ?? '',
          );
        }
      } catch (_) {}
    }
    return StoryBible(outline: trimmed);
  }

  /// Ý tưởng gốc ban đầu của người dùng.
  final String idea;

  /// Bối cảnh, thế giới quan, hệ thống sức mạnh / quy tắc thế giới.
  final String setting;

  /// Thiết lập nhân vật (chính, phụ, phản diện, tính cách, quan hệ).
  final String characters;

  /// Dàn ý cốt truyện, các hồi/arc, nút thắt dự kiến.
  final String outline;

  /// Tóm tắt diễn biến các chương đã viết (tích lũy theo từng chương).
  final String summary;

  bool get isEmpty =>
      idea.trim().isEmpty &&
      setting.trim().isEmpty &&
      characters.trim().isEmpty &&
      outline.trim().isEmpty &&
      summary.trim().isEmpty;

  StoryBible copyWith({
    String? idea,
    String? setting,
    String? characters,
    String? outline,
    String? summary,
  }) => StoryBible(
    idea: idea ?? this.idea,
    setting: setting ?? this.setting,
    characters: characters ?? this.characters,
    outline: outline ?? this.outline,
    summary: summary ?? this.summary,
  );

  /// Thêm một lần góp ý của tác giả vào cuối mục [idea] để lưu lịch sử và
  /// đối chiếu cho các chương sau.
  StoryBible appendFeedback(String feedback) {
    final clean = feedback.trim();
    if (clean.isEmpty) return this;
    final current = idea.trim();
    final line = '- Góp ý: $clean';
    final next = current.isEmpty ? line : '$current\n$line';
    return copyWith(idea: next);
  }

  /// Thêm tóm tắt một chương mới vào mục [summary].
  StoryBible appendChapterSummary(int chapterNumber, String chapterSummary) {
    final clean = chapterSummary.trim();
    if (clean.isEmpty) return this;
    final entry = 'Chương $chapterNumber:\n$clean';
    final next = summary.trim().isEmpty ? entry : '${summary.trim()}\n\n$entry';
    return copyWith(summary: next);
  }

  String toJsonString() {
    if (isEmpty) return '';
    return jsonEncode({
      'idea': idea.trim(),
      'setting': setting.trim(),
      'characters': characters.trim(),
      'outline': outline.trim(),
      'summary': summary.trim(),
    });
  }
}
