/// Một mục (từ/Kanji) làm nguồn sinh câu Quick Quiz.
class QuizItem {
  const QuizItem({
    required this.uid,
    required this.type,
    required this.packId,
    required this.word,
    required this.meaning,
    this.reading,
    this.readings = const {},
  });

  final String uid;

  /// `vocab` | `kanji`.
  final String type;
  final String packId;

  /// Từ (vocab.word) hoặc chữ Kanji.
  final String word;
  final String meaning;

  /// Cách đọc dùng làm đáp án đúng; `null` nếu không có hoặc trùng chữ viết (từ viết bằng kana).
  final String? reading;

  /// Mọi cách đọc hợp lệ (Kanji có nhiều âm) — đáp án nhiễu không được trùng bất kỳ giá trị nào ở đây.
  final Set<String> readings;
}
