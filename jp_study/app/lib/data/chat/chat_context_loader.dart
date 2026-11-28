import 'package:drift/drift.dart' hide Column;
import 'package:jpack_core/jpack_core.dart';

import '../content/content_repository.dart';
import '../grammar/grammar_drill_ref.dart';
import '../mistakes/mistake_question_resolver.dart';
import '../mistakes/mistake_repository.dart';
import '../notes/notes_repository.dart' show noteCardType;
import '../progress_db/progress_database.dart';
import 'chat_context_ref.dart';
import 'chat_models.dart';
import 'context_builder.dart';
import 'kaiwa_scenarios.dart';
import 'prompts.dart';

/// Gom dữ liệu từ repository có sẵn thành [ChatContextInput] rồi system prompt hoàn chỉnh. Chỉ ĐỌC.
class ChatContextLoader {
  ChatContextLoader({required this.content, required this.progress, required this.mistakes, required this.resolver});

  final ContentRepository content;
  final ProgressDatabase progress;
  final MistakeRepository mistakes;
  final MistakeQuestionResolver resolver;

  /// System prompt cho một lượt gửi của phiên [mode] gắn với [contextUid]. [sendContext] = cài đặt
  /// "Gửi ngữ cảnh học": tắt thì không có thẻ hay quên/lỗi gần đây (mục `attached` vẫn có vì người dùng chủ động hỏi).
  Future<String> systemPrompt({required String mode, String? contextUid, required bool sendContext}) async {
    final input = await load(contextUid: contextUid, sendContext: sendContext);
    return buildSystemPrompt(
      mode: mode,
      level: input.level,
      contextJson: buildContextJson(input, sendWeak: sendContext),
      scenario: mode == ChatMode.kaiwa ? kaiwaScenarioFor(contextUid) : null,
    );
  }

  Future<ChatContextInput> load({String? contextUid, required bool sendContext}) async {
    final ref = ChatContextRef.parse(contextUid);
    return ChatContextInput(
      level: await _level(),
      attachment: ref == null ? null : await _attachment(ref),
      weakItems: sendContext ? await _weakItems() : const [],
      recentMistakes: sendContext ? await _recentMistakes() : const [],
    );
  }

  /// Cấp JLPT cao nhất (khó nhất, N1 > N5) trong các gói đang bật; mặc định N5.
  Future<String> _level() async {
    var best = 5;
    for (final p in await content.enabledPacks()) {
      final m = RegExp(r'^N([1-5])$').firstMatch((p.jlptLevel ?? '').trim().toUpperCase());
      if (m != null && int.parse(m.group(1)!) < best) best = int.parse(m.group(1)!);
    }
    return 'N$best';
  }

  Future<ChatAttachment?> _attachment(ChatContextRef ref) async {
    if (ref.kind == ChatContextRef.kaiwaKind) {
      final s = kaiwaScenarioById(ref.uid);
      return s == null
          ? null
          : ScenarioAttachment(title: s.titleVi, level: s.level, botRole: s.botRoleVi, goal: s.goalVi);
    }
    final coach = ref.coachItem;
    if (coach != null) return _practiceItem(coach.type, coach.uid);
    if (ref.kind == ChatContextRef.grammarKind) {
      final g = await content.grammar(ref.uid);
      return g == null
          ? null
          : grammarAttachment(g.row.pattern, g.row.meaningVi, g.row.usageNotes, g.row.compareNotes, g.examples);
    }
    final drill = parseDrillUid(ref.uid);
    if (drill != null) {
      final g = await content.grammar(drill.grammarUid);
      final d = g == null ? null : GrammarDrillRef.tryCreate(g.row.uid, drill.index, g.extras);
      return d == null ? null : drillAttachment(d.drill);
    }
    final q = await resolver.resolve(_fakeRow(ref.uid));
    return q == null ? null : questionAttachment(q, chosen: ref.chosen);
  }

  Future<PracticeAttachment?> _practiceItem(String type, String uid) async {
    if (type == 'vocab') {
      final v = await content.vocab(uid);
      if (v == null) return null;
      final e = v.examples.isEmpty ? null : v.examples.first;
      return PracticeAttachment(
        kind: 'vocab',
        text: v.row.word,
        reading: v.row.reading,
        meaning: v.row.meaningVi,
        example: e == null ? null : (jp: e.jp, vi: e.vi),
      );
    }
    final g = await content.grammar(uid);
    if (g == null) return null;
    final e = g.examples.isEmpty ? null : g.examples.first;
    return PracticeAttachment(
      kind: 'grammar',
      text: g.row.pattern,
      meaning: g.row.meaningVi,
      usage: g.row.usageNotes,
      example: e == null ? null : (jp: e.jp, vi: e.vi),
    );
  }

  Future<List<WeakItem>> _weakItems() async {
    final rows =
        await (progress.select(progress.srsCards)
              ..where((t) => t.lapses.isBiggerOrEqualValue(1) & t.itemType.isNotValue(noteCardType))
              ..orderBy([(t) => OrderingTerm.desc(t.lapses), (t) => OrderingTerm.asc(t.itemUid)])
              ..limit(maxWeakItems * 3))
            .get();
    final out = <WeakItem>[];
    for (final r in rows) {
      if (out.length >= maxWeakItems) break;
      final w = await _describe(r);
      if (w != null) out.add(w);
    }
    return out;
  }

  Future<WeakItem?> _describe(SrsCardRow r) async {
    switch (r.itemType) {
      case 'vocab':
        final v = await content.vocab(r.itemUid);
        return v == null ? null : WeakItem(text: v.row.word, meaning: v.row.meaningVi, lapses: r.lapses);
      case 'kanji':
        final k = await content.kanji(r.itemUid);
        return k == null ? null : WeakItem(text: k.row.character, meaning: k.row.meaningVi, lapses: r.lapses);
      case 'grammar':
        final g = await content.grammar(r.itemUid);
        return g == null ? null : WeakItem(text: g.row.pattern, meaning: g.row.meaningVi, lapses: r.lapses);
    }
    return null;
  }

  Future<List<String>> _recentMistakes() async {
    final out = <String>[];
    for (final row in await mistakes.unresolved()) {
      if (out.length >= maxRecentMistakes) break;
      final q = await resolver.resolve(row);
      if (q != null) {
        final a = questionAttachment(q);
        out.add(a.correct == null ? a.prompt : '${a.prompt} → ${a.correct}');
        continue;
      }
      final d = await resolver.resolveDrill(row);
      if (d != null) {
        final a = drillAttachment(d.drill);
        out.add(a.correct == null ? a.prompt : '${a.prompt} → ${a.correct}');
      }
    }
    return out;
  }

  // Resolver nhận MistakeRow; chỉ `questionUid` được dùng để dựng lại câu.
  static MistakeRow _fakeRow(String uid) => MistakeRow(
    questionUid: uid,
    source: 'drill',
    itemUidsJson: '[]',
    wrongCount: 1,
    lastWrongAt: 0,
    isResolved: false,
  );
}

GrammarAttachment grammarAttachment(
  String pattern,
  String meaning,
  String? usage,
  String? compare,
  List<Example> examples,
) => GrammarAttachment(
  pattern: pattern,
  meaning: meaning,
  usage: usage,
  compare: compare,
  examples: [for (final e in examples.take(2)) (jp: e.jp, vi: e.vi)],
);

/// Câu hỏi của gói → đính kèm dạng chữ. [chosen] là chỉ số đáp án người dùng đã chọn (nếu biết).
QuestionAttachment questionAttachment(Question q, {int? chosen}) {
  String? at(List<String> l, int? i) => i != null && i >= 0 && i < l.length ? l[i] : null;
  switch (q) {
    case McqQuestion():
      return QuestionAttachment(
        prompt: q.promptJp,
        options: q.options,
        correct: at(q.options, q.correctIndex),
        chosen: at(q.options, chosen),
        explanation: q.explanationVi,
      );
    case ReadingMcqQuestion():
      return QuestionAttachment(
        prompt: q.promptJp,
        options: q.options,
        correct: at(q.options, q.correctIndex),
        chosen: at(q.options, chosen),
        explanation: q.explanationVi,
      );
    case ListeningMcqQuestion():
      return QuestionAttachment(
        prompt: q.promptJp ?? 'Câu nghe hiểu',
        options: q.options,
        correct: at(q.options, q.correctIndex),
        chosen: at(q.options, chosen),
        explanation: q.explanationVi,
        script: '${q.scriptJp} (${q.scriptVi})',
      );
    case StarOrderQuestion():
      return QuestionAttachment(
        prompt: '${q.promptPrefix}＿＿＿★＿＿${q.promptSuffix}',
        options: q.pieces,
        correct: '${q.promptPrefix}${q.correctOrder.map((i) => q.pieces[i]).join()}${q.promptSuffix}',
        chosen: at(q.pieces, chosen),
        explanation: q.explanationVi,
      );
  }
}

/// Mini-drill ngữ pháp → đính kèm dạng chữ.
QuestionAttachment drillAttachment(MiniDrill d) => switch (d) {
  BuildDrill() => QuestionAttachment(
    prompt: 'Xếp câu theo nghĩa: ${d.vi}',
    options: d.chunks,
    correct: d.chunks.join(),
    explanation: d.explanationVi,
  ),
  ClozeDrill() => QuestionAttachment(
    prompt: d.promptJp,
    options: d.options,
    correct: d.correctIndex >= 0 && d.correctIndex < d.options.length ? d.options[d.correctIndex] : null,
    explanation: d.explanationVi,
  ),
  SpotErrorDrill() => QuestionAttachment(
    prompt: 'Tìm chỗ sai trong câu: ${d.sentenceChunks.join()}',
    correct: d.correction,
    explanation: d.explanationVi,
  ),
};

/// Tiêu đề phiên cho mục đính kèm.
String senseiTitleFor(String? what) => what == null || what.trim().isEmpty ? 'Hỏi Sensei' : 'Hỏi về: ${what.trim()}';

/// Chip gợi ý phù hợp với loại ngữ cảnh.
List<String> suggestionsFor(String mode, ChatContextRef? ref) {
  if (mode == ChatMode.sentenceCoach) return const [];
  if (mode == ChatMode.kaiwa) return kaiwaScenarioFor(ref?.encode())?.suggestions ?? const [];
  if (mode == ChatMode.free || ref == null) return freeSuggestions;
  return ref.kind == ChatContextRef.questionKind ? senseiSuggestions : senseiSuggestions.take(2).toList();
}
