import 'dart:math';

import 'package:drift/drift.dart' hide Column;
import 'package:jpack_core/jpack_core.dart';

import '../content/content_repository.dart';
import '../grammar/grammar_drill_ref.dart';
import '../mistakes/mistake_question_resolver.dart';
import '../mistakes/mistake_repository.dart';
import '../progress_db/progress_database.dart';
import '../quiz/quiz_generator.dart';
import 'offline_drill_bot.dart';

/// Dựng bộ câu cho bot đố offline từ dữ liệu có sẵn (Sổ lỗi sai, mini-drill, thẻ hay quên). Chỉ ĐỌC, không mạng.
class OfflineDrillLoader {
  OfflineDrillLoader({
    required this.content,
    required this.progress,
    required this.mistakes,
    required this.resolver,
    required this.random,
  });

  final ContentRepository content;
  final ProgressDatabase progress;
  final MistakeRepository mistakes;
  final MistakeQuestionResolver resolver;

  /// Dùng cho đáp án nhiễu của câu "nghĩa của X"; truyền `Random(seed)` để lặp lại được (DEV_RULES §8.6).
  final Random random;

  Future<List<BotQuestion>> load() async {
    final fromMistakes = await _mistakeQuestions();
    final used = {for (final q in fromMistakes) q.uid};
    final drills = await _relatedDrills(fromMistakes, used);
    return selectBotQuestions(mistakes: fromMistakes, drills: drills, weak: await _weakCards());
  }

  Future<List<BotQuestion>> _mistakeQuestions() async {
    final out = <BotQuestion>[];
    for (final row in await mistakes.unresolved()) {
      if (out.length >= maxBotMistakes) break;
      final q = await resolver.resolve(row);
      if (q != null && _playable(q)) {
        out.add(BotQuestion(uid: row.questionUid, source: BotSource.mistake, question: q, mistakeRow: row));
        continue;
      }
      if (q != null) continue; // loại câu chưa có widget trả lời (đọc hiểu/nghe)
      final d = await resolver.resolveDrill(row);
      if (d != null) out.add(BotQuestion(uid: row.questionUid, source: BotSource.mistake, drill: d, mistakeRow: row));
    }
    return out;
  }

  /// Mini-drill (tối đa 2/mẫu) của các mẫu ngữ pháp liên quan tới câu sai, bỏ drill đã có trong [exclude].
  Future<List<BotQuestion>> _relatedDrills(List<BotQuestion> mistakeQs, Set<String> exclude) async {
    final grammarUids = <String>[];
    void add(String u) {
      if (!grammarUids.contains(u)) grammarUids.add(u);
    }

    for (final q in mistakeQs) {
      final row = q.mistakeRow!;
      final parsed = parseDrillUid(row.questionUid);
      if (parsed != null) add(parsed.grammarUid);
      final linked = MistakeRepository.itemUidsOf(row);
      final types = await content.itemTypesOf(linked);
      for (final u in linked) {
        if (types[u] == 'grammar') add(u);
      }
    }
    final out = <BotQuestion>[];
    for (final gu in grammarUids) {
      final g = await content.grammar(gu);
      if (g == null) continue;
      var n = 0;
      for (final ref in GrammarDrillRef.allOf(gu, g.extras)) {
        if (n >= 2) break;
        if (exclude.contains(ref.uid)) continue;
        out.add(BotQuestion(uid: ref.uid, source: BotSource.grammarDrill, drill: ref));
        n++;
      }
    }
    return out;
  }

  /// Thẻ vocab/kanji có `lapses ≥ 2`, nhiều nhất trước: câu "Nghĩa của 「X」 là gì?" (4 lựa chọn từ Quick Quiz).
  Future<List<BotQuestion>> _weakCards() async {
    final cards =
        await (progress.select(progress.srsCards)
              ..where((t) => t.lapses.isBiggerOrEqualValue(2) & t.itemType.isIn(const ['vocab', 'kanji']))
              ..orderBy([(t) => OrderingTerm.desc(t.lapses), (t) => OrderingTerm.asc(t.itemUid)])
              ..limit(maxBotWeak * 3))
            .get();
    if (cards.isEmpty) return const [];
    final pool = await content.quizItems();
    final gen = QuizGenerator(random);
    final out = <BotQuestion>[];
    for (final c in cards) {
      if (out.length >= maxBotWeak) break;
      final item = pool.where((i) => i.uid == c.itemUid).firstOrNull;
      if (item == null) continue;
      final q = gen.rebuild(item, [
        for (final i in pool)
          if (i.packId == item.packId) i,
      ], QuizKind.wordToMeaning);
      if (q != null) out.add(BotQuestion(uid: q.uid, source: BotSource.weakCard, question: q));
    }
    return out;
  }
}

/// Chỉ trắc nghiệm và xếp ★ có widget trả lời trong khung chat (như luồng "Làm lại câu sai").
bool _playable(Question q) => q is McqQuestion || q is StarOrderQuestion;
