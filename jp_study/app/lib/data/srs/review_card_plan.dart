import 'package:jpack_core/jpack_core.dart';

import '../content/study_models.dart';
import 'review_mode.dart';

/// Cách hiển thị một thẻ ôn: chế độ đã chọn + dữ liệu đi kèm (câu điền khuyết, audio nghe).
class CardPlan {
  const CardPlan({this.mode = ReviewMode.flip, this.cloze, this.clozeExample, this.mediaDir, this.audioRef, this.hint});

  /// Lật thẻ, không dữ liệu phụ (loại thẻ không có chế độ khác, hoặc thiếu dữ liệu).
  static const flip = CardPlan();

  final ReviewMode mode;

  /// Câu có chỗ trống (chỉ khi [mode] = cloze) và ví dụ gốc của nó (để lấy nghĩa/audio).
  final ClozeResult? cloze;
  final Example? clozeExample;

  /// Thư mục gói + file audio cần phát (chế độ nghe: audio từ).
  final String? mediaDir, audioRef;

  /// Gợi ý xám dưới câu điền khuyết (nghĩa của từ / mẫu ngữ pháp).
  final String? hint;
}

/// Tìm câu ví dụ đầu tiên che được từ; `null` nếu không có (khi đó dùng lật thẻ).
({ClozeResult cloze, Example example})? findVocabCloze(VocabItem v) {
  for (final e in v.examples) {
    final c = makeCloze(e.jp, target: v.row.word, reading: v.row.reading, pos: v.row.pos);
    if (c != null) return (cloze: c, example: e);
  }
  return null;
}

({ClozeResult cloze, Example example})? findGrammarCloze(GrammarItem g) {
  for (final e in g.examples) {
    final c = makeGrammarCloze(e.jp, pattern: g.row.pattern, highlight: e.highlight);
    if (c != null) return (cloze: c, example: e);
  }
  return null;
}

/// Lập kế hoạch cho thẻ từ vựng. [audioExists] kiểm file audio thật sự có trong gói (thiếu → không chọn chế độ nghe).
CardPlan planVocab(
  VocabItem v, {
  required String uid,
  required int reps,
  required bool modesEnabled,
  required bool typingEnabled,
  required bool Function(String mediaDir, String ref) audioExists,
}) {
  final cloze = findVocabCloze(v);
  final audioRef = v.row.audioPath;
  final hasAudio = audioRef != null && audioRef.isNotEmpty && audioExists(v.mediaDir, audioRef);
  final mode = chooseReviewMode(
    type: 'vocab',
    reps: reps,
    uid: uid,
    modesEnabled: modesEnabled,
    typingEnabled: typingEnabled,
    hasCloze: cloze != null,
    hasAudio: hasAudio,
  );
  return switch (mode) {
    ReviewMode.cloze => CardPlan(
      mode: mode,
      cloze: cloze!.cloze,
      clozeExample: cloze.example,
      mediaDir: v.mediaDir,
      hint: v.row.meaningVi,
    ),
    ReviewMode.listen => CardPlan(mode: mode, mediaDir: v.mediaDir, audioRef: audioRef),
    _ => CardPlan(mode: mode),
  };
}

CardPlan planGrammar(GrammarItem g, {required String uid, required int reps, required bool modesEnabled}) {
  final cloze = findGrammarCloze(g);
  final mode = chooseReviewMode(
    type: 'grammar',
    reps: reps,
    uid: uid,
    modesEnabled: modesEnabled,
    typingEnabled: false,
    hasCloze: cloze != null,
    hasAudio: false,
  );
  if (mode != ReviewMode.cloze) return CardPlan(mode: mode);
  return CardPlan(
    mode: mode,
    cloze: cloze!.cloze,
    clozeExample: cloze.example,
    mediaDir: g.mediaDir,
    hint: g.row.meaningVi,
  );
}
