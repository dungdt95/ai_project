import 'dart:math';

import 'package:drift/drift.dart' hide Column;
import 'package:jpack_core/jpack_core.dart' show stripRubyLenient;

import '../../core/clock.dart';
import '../content/content_repository.dart';
import '../progress_db/progress_database.dart';
import '../srs/review_service.dart';
import '../srs/srs_scheduler.dart' show SrsStates;
import 'chat_context_ref.dart';
import 'chat_models.dart';
import 'chat_repository.dart';

/// Mục được chọn cho Sentence Coach. [display] là chữ hiển thị (có ruby), [meaning] là nghĩa tiếng Việt.
class CoachItem {
  const CoachItem({required this.type, required this.uid, required this.display, required this.meaning});

  /// `vocab` hoặc `grammar`.
  final String type, uid, display, meaning;

  ChatContextRef get ref => ChatContextRef.coach(type, uid);

  String get plain => stripRubyLenient(display);
}

final _allKanji = RegExp(r'^[㐀-䶿一-鿿々]+$');
final _anyKanji = RegExp(r'[㐀-䶿一-鿿]');

/// Chữ hiển thị của một từ vựng: toàn chữ Hán → ruby `{字|よみ}`; có chữ Hán lẫn kana → `字（よみ）`; không có Hán → nguyên chữ.
String vocabDisplay(String word, String reading) {
  if (word.contains('{') || reading.trim().isEmpty || reading == word || !_anyKanji.hasMatch(word)) return word;
  return _allKanji.hasMatch(word) ? '{$word|$reading}' : '$word（$reading）';
}

/// Chọn mục cho Sentence Coach. Chỉ ĐỌC (không ghi `srs_cards`/FSRS): thẻ đến hạn theo thứ tự `buildSession`;
/// không có thì thẻ hay quên (`lapses` cao nhất); không có nữa thì một thẻ ngẫu nhiên (inject [random] để test).
class CoachPicker {
  CoachPicker({required this.review, required this.content, required this.progress, required this.random});

  final ReviewService review;
  final ContentRepository content;
  final ProgressDatabase progress;
  final Random random;

  static const _types = {'vocab', 'grammar'};

  /// `null` khi chưa có thẻ từ vựng/ngữ pháp nào để luyện. Bỏ qua uid trong [exclude].
  Future<CoachItem?> pick({Set<String> exclude = const {}}) async {
    final now = review.clock.nowMs();
    for (final e in await review.buildSession()) {
      if (!_types.contains(e.type) || e.state.state == SrsStates.newCard || e.state.dueAt > now) continue;
      if (exclude.contains(e.uid)) continue;
      final item = await _load(e.type, e.uid);
      if (item != null) return item;
    }
    final types = await content.enabledItemTypes();
    final cards =
        await (progress.select(progress.srsCards)
              ..where((t) => t.itemType.isIn(_types))
              ..orderBy([(t) => OrderingTerm.desc(t.lapses), (t) => OrderingTerm.asc(t.itemUid)]))
            .get();
    final usable = [
      for (final c in cards)
        if (!exclude.contains(c.itemUid) && types[c.itemUid] == c.itemType) c,
    ];
    for (final c in usable.where((c) => c.lapses >= 1)) {
      final item = await _load(c.itemType, c.itemUid);
      if (item != null) return item;
    }
    // Ngẫu nhiên: thử lần lượt từ vị trí ngẫu nhiên để bỏ qua thẻ mồ côi.
    if (usable.isEmpty) return null;
    final start = random.nextInt(usable.length);
    for (var i = 0; i < usable.length; i++) {
      final c = usable[(start + i) % usable.length];
      final item = await _load(c.itemType, c.itemUid);
      if (item != null) return item;
    }
    return null;
  }

  Future<CoachItem?> _load(String type, String uid) async {
    if (type == 'vocab') {
      final v = await content.vocab(uid);
      return v == null
          ? null
          : CoachItem(type: type, uid: uid, display: vocabDisplay(v.row.word, v.row.reading), meaning: v.row.meaningVi);
    }
    final g = await content.grammar(uid);
    return g == null ? null : CoachItem(type: type, uid: uid, display: g.row.pattern, meaning: g.row.meaningVi);
  }
}

/// Tin giới thiệu mục (system_note, có ruby) và lời mời đặt câu.
String coachIntroText(CoachItem item, {bool next = false}) {
  final what = item.type == 'vocab' ? 'từ' : 'mẫu ngữ pháp';
  final head = next ? 'Mục tiếp theo' : 'Luyện đặt câu';
  return '$head — $what 「${item.display}」: ${item.meaning}\nHãy viết 1 câu tiếng Nhật dùng $what này.';
}

String coachTitle(CoachItem item) {
  final t = item.plain;
  return 'Luyện câu: ${t.length > 24 ? '${t.substring(0, 24)}…' : t}';
}

/// Tạo/đổi mục của phiên Sentence Coach. Ghi nhớ các mục đã luyện trong phiên (chỉ trong bộ nhớ) để "Mục tiếp theo" không lặp lại.
class CoachService {
  CoachService({required this.repo, required this.picker});

  final ChatRepository repo;
  final CoachPicker picker;
  final _seen = <int, Set<String>>{};

  /// Tạo phiên mới với một mục; `null` nếu chưa có thẻ nào để luyện.
  Future<int?> start() async {
    final item = await picker.pick();
    if (item == null) return null;
    final id = await repo.createSession(
      mode: ChatMode.sentenceCoach,
      title: coachTitle(item),
      contextUid: item.ref.encode(),
    );
    _seen[id] = {item.uid};
    await repo.addMessage(id, role: ChatRole.systemNote, content: coachIntroText(item));
    return id;
  }

  /// Đổi sang mục khác trong cùng phiên (ghi system_note, cập nhật `context_uid`). `false` nếu không có mục nào khác.
  Future<bool> next(int sessionId) async {
    final session = await repo.session(sessionId);
    if (session == null) return false;
    final current = ChatContextRef.parse(session.contextUid)?.coachItem?.uid;
    final seen = _seen.putIfAbsent(sessionId, () => {?current});
    var item = await picker.pick(exclude: {...seen, ?current});
    if (item == null) {
      // Đã luyện hết các mục có thể: bắt đầu vòng mới, chỉ tránh lặp lại mục vừa rồi.
      seen
        ..clear()
        ..addAll({?current});
      item = await picker.pick(exclude: {?current});
    }
    if (item == null) return false;
    seen.add(item.uid);
    await repo.setContext(sessionId, contextUid: item.ref.encode(), title: coachTitle(item));
    await repo.addMessage(sessionId, role: ChatRole.systemNote, content: coachIntroText(item, next: true));
    return true;
  }
}
