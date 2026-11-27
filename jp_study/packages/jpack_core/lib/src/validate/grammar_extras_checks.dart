import '../models/grammar_extras.dart';
import '../ruby/ruby.dart';
import 'context.dart';

/// `highlight` phải là chuỗi con (không rỗng) của [jp] đã bỏ ruby. Ruby sai đã được báo ở nơi khác → bỏ qua.
void checkHighlight(ValidationContext c, String file, String path, String? highlight, String jp) {
  if (highlight == null) return;
  if (highlight.trim().isEmpty) {
    c.error(file, path, 'highlight không được để trống');
    return;
  }
  final segments = tryParseRuby(jp);
  if (segments == null) return;
  final plain = segments.map((e) => e.text).join();
  if (!plain.contains(highlight)) {
    c.error(file, path, 'highlight "$highlight" không phải chuỗi con của câu (đã bỏ ruby): "$plain"');
  }
}

/// Kiểm các trường mở rộng của mẫu ngữ pháp [extras] (đường dẫn gốc [base], vd `[3]`). Chỉ chạy khi có extras.
void checkGrammarExtras(ValidationContext c, String file, String base, GrammarExtras extras) {
  for (var i = 0; i < extras.dialogue.length; i++) {
    final d = extras.dialogue[i];
    final p = '$base.dialogue[$i]';
    c.checkRuby(file, '$p.jp', d.jp);
    checkHighlight(c, file, '$p.highlight', d.highlight, d.jp);
    c.checkRef(file, '$p.audio_ref', d.audioRef, audioExtensions);
  }

  for (var i = 0; i < extras.morphSteps.length; i++) {
    final m = extras.morphSteps[i];
    final p = '$base.morph_steps[$i]';
    if (m.steps.length < 2) {
      c.error(file, '$p.steps', 'cần ít nhất 2 bước (có ${m.steps.length})');
    }
    for (var j = 0; j < m.steps.length; j++) {
      if (m.steps[j].trim().isEmpty) c.error(file, '$p.steps[$j]', 'không được để trống');
      c.checkRuby(file, '$p.steps[$j]', m.steps[j]);
    }
  }

  for (var i = 0; i < extras.commonMistakes.length; i++) {
    final m = extras.commonMistakes[i];
    final p = '$base.common_mistakes[$i]';
    c.checkRuby(file, '$p.wrong_jp', m.wrongJp);
    c.checkRuby(file, '$p.right_jp', m.rightJp);
  }

  for (var i = 0; i < extras.miniDrills.length; i++) {
    _checkDrill(c, file, '$base.mini_drills[$i]', extras.miniDrills[i]);
  }
}

void _checkChunks(ValidationContext c, String file, String path, List<String> chunks) {
  for (var j = 0; j < chunks.length; j++) {
    if (chunks[j].trim().isEmpty) c.error(file, '$path[$j]', 'mảnh không được để trống');
    c.checkRuby(file, '$path[$j]', chunks[j]);
  }
}

/// So sánh hai chuỗi tiếng Nhật bỏ qua ruby (nếu ruby sai thì so nguyên văn).
String _plain(String s) => tryParseRuby(s) == null ? s : stripRuby(s);

void _checkDrill(ValidationContext c, String file, String p, MiniDrill drill) {
  switch (drill) {
    case BuildDrill():
      if (drill.chunks.length < 3) {
        c.error(file, '$p.chunks', 'cần ít nhất 3 mảnh để xếp (có ${drill.chunks.length})');
      }
      _checkChunks(c, file, '$p.chunks', drill.chunks);
    case ClozeDrill():
      c.checkRuby(file, '$p.prompt_jp', drill.promptJp);
      final n = drill.options.length;
      if (n < 2 || n > 6) c.error(file, '$p.options', 'cần 2–6 lựa chọn (có $n)');
      final seen = <String>{};
      for (var j = 0; j < n; j++) {
        final o = drill.options[j];
        if (o.trim().isEmpty) {
          c.error(file, '$p.options[$j]', 'lựa chọn không được để trống');
        } else if (!seen.add(_plain(o).trim())) {
          c.error(file, '$p.options[$j]', 'lựa chọn "$o" bị trùng');
        }
        c.checkRuby(file, '$p.options[$j]', o);
      }
      if (drill.correctIndex < 0 || drill.correctIndex >= n) {
        c.error(file, '$p.correct_index', 'correct_index ${drill.correctIndex} ngoài phạm vi 0..${n - 1}');
      }
    case SpotErrorDrill():
      _checkChunks(c, file, '$p.sentence_chunks', drill.sentenceChunks);
      c.checkRuby(file, '$p.correction', drill.correction);
      final n = drill.sentenceChunks.length;
      if (drill.errorIndex < 0 || drill.errorIndex >= n) {
        c.error(file, '$p.error_index', 'error_index ${drill.errorIndex} ngoài phạm vi 0..${n - 1}');
      } else if (_plain(drill.sentenceChunks[drill.errorIndex]).trim() == _plain(drill.correction).trim()) {
        c.error(
          file,
          '$p.correction',
          'correction không được trùng với mảnh sai "${drill.sentenceChunks[drill.errorIndex]}"',
        );
      }
  }
}
