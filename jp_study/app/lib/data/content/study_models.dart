import 'package:jpack_core/jpack_core.dart';

import '../content_db/content_database.dart';

/// Một bài học kèm gói chứa nó và số mục (cho màn danh sách bài).
class LessonSummary {
  const LessonSummary({
    required this.lesson,
    required this.pack,
    required this.vocabCount,
    required this.kanjiCount,
    required this.grammarCount,
  });

  final LessonRow lesson;
  final PackRow pack;
  final int vocabCount, kanjiCount, grammarCount;
}

class VocabItem {
  const VocabItem({required this.row, required this.examples, required this.mediaDir});

  final VocabRow row;
  final List<Example> examples;

  /// Thư mục gói (tên tương đối trong `packs/`) để ghép đường dẫn audio.
  final String mediaDir;
}

class KanjiItem {
  const KanjiItem({required this.row, required this.onyomi, required this.kunyomi, required this.radicals});

  final KanjiRow row;
  final List<String> onyomi, kunyomi, radicals;
}

class GrammarItem {
  const GrammarItem({required this.row, required this.examples, required this.mediaDir, this.extras});

  final GrammarRow row;
  final List<Example> examples;
  final String mediaDir;

  /// Trường mở rộng M10 (hội thoại, biến đổi, lỗi hay gặp, mini drill); `null` → giữ 3 tab M8.
  final GrammarExtras? extras;
}

/// Toàn bộ nội dung của một bài.
class LessonContent {
  const LessonContent({
    required this.lesson,
    required this.pack,
    required this.vocabs,
    required this.kanjis,
    required this.grammars,
  });

  final LessonRow lesson;
  final PackRow pack;
  final List<VocabItem> vocabs;
  final List<KanjiItem> kanjis;
  final List<GrammarItem> grammars;
}

/// Bộ lọc danh sách bài.
class LessonFilter {
  const LessonFilter({this.packId, this.jlptLevel});

  final String? packId, jlptLevel;

  @override
  bool operator ==(Object other) => other is LessonFilter && other.packId == packId && other.jlptLevel == jlptLevel;

  @override
  int get hashCode => Object.hash(packId, jlptLevel);
}
