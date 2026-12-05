import '../../../core/util/vi_normalize.dart';
import 'lrc_parser.dart';
import 'lyrics_lint.dart';
import 'lyrics_proofread_guard.dart';
import 'lyrics_reference_check.dart';

/// Cửa sổ nghe tối đa cho một lượt (dài hơn thì cắt quanh phần giữa).
const int kVerifyMaxWindowMs = 30000;

/// Số lượt nghe tối đa mỗi lần chạy.
const int kVerifyMaxListens = 6;

/// Khoảng cách tối thiểu giữa câu chèn và câu kề bên khi kẹp mốc.
const int kVerifyMinGapMs = 300;

/// Sai số cho phép khi mốc AI trả về hơi lệch ra ngoài cửa sổ của câu hỏi.
const int _startSlackMs = 500;

/// Thời gian nghe thêm sau câu cuối bài (không có câu kế để làm mốc).
const int _tailMs = 8000;

enum VerifyKind {
  /// Câu LRC nghi thiếu: có thật sự được hát không, hát lúc nào.
  missingLine,

  /// Câu có từ được bổ sung từ LRC: từ đó có được hát không.
  addedWords,
}

/// Một câu hỏi cho AI nghe.
class VerifyQuestion {
  const VerifyQuestion({
    required this.kind,
    required this.lineIndex,
    required this.text,
    required this.startMs,
    required this.endMs,
    this.refIndex = -1,
    this.altText,
    this.addedCount = 0,
    this.prevText,
    this.nextText,
    this.trimmed = false,
  });

  final VerifyKind kind;

  /// Loại A: chỉ số câu lời đứng TRƯỚC chỗ nghi thiếu. Loại B: chỉ số chính câu có từ bổ sung.
  final int lineIndex;

  /// Loại A: chỉ số câu LRC nghi thiếu (-1 với loại B).
  final int refIndex;

  /// Loại A: câu LRC nghi thiếu. Loại B: phiên bản 1 (CÓ từ bổ sung).
  final String text;

  /// Loại B: phiên bản 2 (KHÔNG có từ bổ sung).
  final String? altText;
  final int addedCount;

  /// Loại A: hai câu lời kẹp hai bên (ngữ cảnh cho AI).
  final String? prevText;
  final String? nextText;

  /// Cửa sổ nghe riêng của câu hỏi (mili-giây trong bài gốc).
  final int startMs;
  final int endMs;

  /// Cửa sổ đã bị cắt bớt vì dài hơn [kVerifyMaxWindowMs].
  final bool trimmed;

  String get label => text;
}

/// Một lượt nghe: một đoạn âm thanh + các câu hỏi nằm trong đó.
class VerifyWindow {
  const VerifyWindow({
    required this.startMs,
    required this.endMs,
    required this.questions,
    this.trimmed = false,
  });

  final int startMs;
  final int endMs;
  final List<VerifyQuestion> questions;
  final bool trimmed;
}

class VerifyPlan {
  const VerifyPlan({this.windows = const [], this.skipped = const []});

  final List<VerifyWindow> windows;

  /// Câu hỏi vượt giới hạn số lượt nghe: chỉ báo.
  final List<VerifyQuestion> skipped;

  bool get isEmpty => windows.isEmpty;

  List<VerifyQuestion> get allQuestions => [
        for (final w in windows) ...w.questions,
        ...skipped,
      ];
}

class _Win {
  _Win(VerifyQuestion q)
      : start = q.startMs,
        end = q.endMs,
        trimmed = q.trimmed,
        questions = [q];
  int start;
  int end;
  bool trimmed;
  final List<VerifyQuestion> questions;

  bool overlaps(_Win o) => start < o.end && o.start < end;

  int mergedLength(_Win o) =>
      (end > o.end ? end : o.end) - (start < o.start ? start : o.start);

  void absorb(_Win o) {
    if (o.start < start) start = o.start;
    if (o.end > end) end = o.end;
    trimmed = trimmed || o.trimmed;
    questions.addAll(o.questions);
  }
}

/// Chọn các chỗ cần AI nghe lại từ kết quả đối chiếu LRC ([ref]) và [lines] (đã có mốc).
/// Lời không có mốc thời gian không tạo kế hoạch.
VerifyPlan buildVerifyPlan(
  List<LyricLine> lines,
  ReferenceCheckResult ref, {
  int? durationMs,
  int maxListens = kVerifyMaxListens,
  int maxWindowMs = kVerifyMaxWindowMs,
}) {
  final total = (durationMs != null && durationMs > 0) ? durationMs : null;

  // Cắt cửa sổ về [0, độ dài bài] và về tối đa [maxWindowMs] quanh phần giữa.
  VerifyQuestion? place(
    VerifyKind kind,
    int i,
    int rawStart,
    int rawEnd, {
    int refIndex = -1,
    String text = '',
    String? altText,
    int addedCount = 0,
    String? prevText,
    String? nextText,
  }) {
    var s = rawStart < 0 ? 0 : rawStart;
    var e = total != null && rawEnd > total ? total : rawEnd;
    if (e - s < 500) return null;
    var trimmed = false;
    if (e - s > maxWindowMs) {
      final mid = (s + e) ~/ 2;
      s = mid - maxWindowMs ~/ 2;
      e = s + maxWindowMs;
      if (s < 0) {
        s = 0;
        e = maxWindowMs;
      }
      trimmed = true;
    }
    return VerifyQuestion(
      kind: kind,
      lineIndex: i,
      refIndex: refIndex,
      text: text,
      altText: altText,
      addedCount: addedCount,
      prevText: prevText,
      nextText: nextText,
      startMs: s,
      endMs: e,
      trimmed: trimmed,
    );
  }

  final aQs = <VerifyQuestion>[];
  for (final m in ref.missing) {
    final i = m.afterLineIndex;
    if (i < 0 || i >= lines.length) continue;
    final t0 = lines[i].time;
    if (t0 == null) continue;
    final hasNext = i + 1 < lines.length;
    final t1 = hasNext ? lines[i + 1].time : null;
    if (hasNext && t1 == null) continue;
    final q = place(
      VerifyKind.missingLine,
      i,
      t0.inMilliseconds - 1000,
      t1 != null ? t1.inMilliseconds + 1000 : t0.inMilliseconds + _tailMs,
      refIndex: m.refIndex,
      text: m.text,
      prevText: lines[i].text,
      nextText: hasNext ? lines[i + 1].text : null,
    );
    if (q != null) aQs.add(q);
  }

  final bQs = <VerifyQuestion>[];
  for (final a in ref.additions) {
    final i = a.lineIndex;
    if (i < 0 || i >= lines.length) continue;
    final t0 = lines[i].time;
    if (t0 == null) continue;
    final t1 = i + 1 < lines.length ? lines[i + 1].time : null;
    final q = place(
      VerifyKind.addedWords,
      i,
      t0.inMilliseconds - 1000,
      t1 != null ? t1.inMilliseconds + 500 : t0.inMilliseconds + _tailMs,
      text: a.after,
      altText: a.before,
      addedCount: a.added.length,
    );
    if (q != null) bQs.add(q);
  }
  // Ưu tiên loại A (theo thứ tự bài), rồi loại B nhiều từ bổ sung nhất trước.
  final byAdded = [...bQs]..sort((a, b) {
      final c = b.addedCount.compareTo(a.addedCount);
      return c != 0 ? c : a.lineIndex.compareTo(b.lineIndex);
    });
  final ordered = [...aQs, ...byAdded];

  final wins = <_Win>[];
  final skipped = <VerifyQuestion>[];
  for (final q in ordered) {
    final w = _Win(q);
    _Win? target;
    for (final x in wins) {
      if (x.overlaps(w) && x.mergedLength(w) <= maxWindowMs) {
        target = x;
        break;
      }
    }
    if (target != null) {
      target.absorb(w);
    } else if (wins.length < maxListens) {
      wins.add(w);
    } else {
      skipped.add(q);
    }
  }

  // Cửa sổ vừa lớn lên có thể chồng lên cửa sổ khác: gộp tiếp nếu không vượt giới hạn.
  var changed = true;
  while (changed) {
    changed = false;
    outer:
    for (var a = 0; a < wins.length; a++) {
      for (var b = a + 1; b < wins.length; b++) {
        if (wins[a].overlaps(wins[b]) && wins[a].mergedLength(wins[b]) <= maxWindowMs) {
          wins[a].absorb(wins[b]);
          wins.removeAt(b);
          changed = true;
          break outer;
        }
      }
    }
  }

  wins.sort((a, b) => a.start.compareTo(b.start));
  return VerifyPlan(
    windows: [
      for (final w in wins)
        VerifyWindow(
          startMs: w.start,
          endMs: w.end,
          trimmed: w.trimmed,
          questions: [...w.questions]..sort((a, b) {
              final c = a.lineIndex.compareTo(b.lineIndex);
              return c != 0 ? c : a.refIndex.compareTo(b.refIndex);
            }),
        ),
    ],
    skipped: skipped,
  );
}

// ---------------------------------------------------------------------------
// Đọc câu trả lời của AI
// ---------------------------------------------------------------------------

/// Câu trả lời cho một câu hỏi, đã quy về mốc tuyệt đối trong bài.
class VerifyAnswer {
  const VerifyAnswer({
    required this.question,
    this.sung,
    this.absStartMs,
    this.text,
    this.version,
  });

  final VerifyQuestion question;

  /// Loại A: có được hát không.
  final bool? sung;

  /// Loại A: mốc bắt đầu hát (mili-giây trong bài gốc).
  final int? absStartMs;
  final String? text;

  /// Loại B: 1 / 2 / khác (0 hoặc null).
  final int? version;
}

/// Đọc mốc "5.2", "05.2", "1:05.5", "00:05" hoặc số (giây) thành mili-giây.
int? parseVerifyStartMs(Object? v) {
  if (v is num) {
    return v < 0 || v.isNaN || v.isInfinite ? null : (v * 1000).round();
  }
  if (v is! String) return null;
  final s = v.trim().replaceAll(',', '.').replaceAll(RegExp(r'[\[\]sS]'), '');
  if (s.isEmpty) return null;
  final parts = s.split(':');
  if (parts.length > 3) return null;
  var total = 0.0;
  for (final p in parts) {
    final x = double.tryParse(p.trim());
    if (x == null || x < 0) return null;
    total = total * 60 + x;
  }
  return (total * 1000).round();
}

bool? _asBool(Object? v) {
  if (v is bool) return v;
  if (v is String) {
    final s = v.trim().toLowerCase();
    if (s == 'true' || s == 'có' || s == 'co' || s == 'yes') return true;
    if (s == 'false' || s == 'không' || s == 'khong' || s == 'no') return false;
  }
  return null;
}

int? _asInt(Object? v) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v.trim());
  return null;
}

/// Đọc `{"answers":[{"q":0,...}]}` thành danh sách [VerifyAnswer]. "q" là chỉ số trong
/// [questions]; mốc "start" được cộng [clipStartMs] (0 khi hỏi trên cả file, mốc tuyệt đối).
/// Mục rác/không hợp lệ bị bỏ qua; không bao giờ ném lỗi.
List<VerifyAnswer> parseVerifyAnswers(
  dynamic decoded,
  List<VerifyQuestion> questions, {
  int clipStartMs = 0,
}) {
  final raw = decoded is Map
      ? decoded['answers']
      : (decoded is List ? decoded : null);
  if (raw is! List) return const [];
  final out = <VerifyAnswer>[];
  final seen = <int>{};
  for (final item in raw) {
    if (item is! Map) continue;
    final q = _asInt(item['q']);
    if (q == null || q < 0 || q >= questions.length || !seen.add(q)) continue;
    final start = parseVerifyStartMs(item['start']);
    final text = item['text'];
    out.add(VerifyAnswer(
      question: questions[q],
      sung: _asBool(item['sung']),
      absStartMs: start == null ? null : clipStartMs + start,
      text: text is String ? text : null,
      version: _asInt(item['version']),
    ));
  }
  return out;
}

// ---------------------------------------------------------------------------
// Áp dụng kết quả nghe lại
// ---------------------------------------------------------------------------

class VerifyOutcome {
  const VerifyOutcome({
    required this.lines,
    this.insertedIndexes = const {},
    this.keptWords = 0,
    this.removedWords = 0,
    this.replacedLines = 0,
    this.notSung = const [],
    this.unresolved = const [],
    this.coveredRefIndexes = const {},
    this.listens = 0,
    this.failedListens = 0,
    this.usedFallback = false,
  });

  /// Lời sau khi nghe lại (có thể có thêm câu chèn).
  final List<LyricLine> lines;

  /// Chỉ số (trong [lines]) của các câu mới chèn.
  final Set<int> insertedIndexes;
  final int keptWords;
  final int removedWords;

  /// Số câu loại B được thay bằng chữ AI nghe (phiên bản "khác").
  final int replacedLines;

  /// Câu LRC đã xác nhận KHÔNG được hát (không chèn).
  final List<String> notSung;

  /// Câu hỏi chưa xác nhận được (không có/không hợp lệ/lỗi nghe/vượt giới hạn).
  final List<VerifyQuestion> unresolved;

  /// Chỉ số câu LRC nghi thiếu đã được đưa ra nghe (kể cả chưa xác nhận được).
  final Set<int> coveredRefIndexes;

  final int listens;
  final int failedListens;
  final bool usedFallback;

  int get insertedCount => insertedIndexes.length;

  bool get changedAnything =>
      insertedCount > 0 || removedWords > 0 || replacedLines > 0;

  VerifyOutcome withListenStats({
    required int listens,
    required int failedListens,
    required bool usedFallback,
  }) =>
      VerifyOutcome(
        lines: lines,
        insertedIndexes: insertedIndexes,
        keptWords: keptWords,
        removedWords: removedWords,
        replacedLines: replacedLines,
        notSung: notSung,
        unresolved: unresolved,
        coveredRefIndexes: coveredRefIndexes,
        listens: listens,
        failedListens: failedListens,
        usedFallback: usedFallback,
      );
}

final _nonAlnum = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
final _wrapChars = RegExp('^[«»"“”\'\\s]+|[«»"“”\'\\s]+\$');

String _key(String s) => foldVietnamese(s).replaceAll(_nonAlnum, ' ').trim();

String _cleanText(String s) => s.replaceAll(_wrapChars, '').trim();

/// Chọn bản đầu tiên không bị lint; không bản nào sạch thì dùng bản đầu.
String _pickClean(List<String> candidates) {
  for (final c in candidates) {
    if (c.trim().isNotEmpty && lintLine(c).isEmpty) return c;
  }
  return candidates.first;
}

class _Ins {
  _Ins(this.q, this.desiredMs, this.text);
  final VerifyQuestion q;
  final int desiredMs;
  final String text;
}

/// Áp dụng câu trả lời của AI lên [lines] (kết quả đối chiếu T9, mốc cùng chỉ số với [questions]).
/// Câu hỏi không có câu trả lời/trả lời không dùng được -> giữ nguyên kết quả cũ và ghi vào
/// [VerifyOutcome.unresolved].
///
/// - Loại A, `sung = true`: chèn câu sau [VerifyQuestion.lineIndex]; mốc = mốc AI trả, kẹp giữa
///   hai câu kề (cách ≥ [kVerifyMinGapMs]). Chữ: AI chép là "bản nghe", LRC là "chuẩn chính tả"
///   -> `guardProofreadLine(heard: AI, fixed: LRC)` (đại từ AI nghe được giữ; lệch quá nhiều
///   thì coi là AI bịa, không chèn).
/// - Loại A, `sung = false`: không chèn.
/// - Loại B: phiên bản 1 giữ từ bổ sung, 2 bỏ từ bổ sung, khác -> chữ AI nghe qua guard với câu hiện tại.
VerifyOutcome applyVerification(
  List<LyricLine> lines,
  List<VerifyQuestion> questions,
  List<VerifyAnswer> answers,
) {
  final byQ = <VerifyQuestion, VerifyAnswer>{};
  for (final a in answers) {
    byQ.putIfAbsent(a.question, () => a);
  }

  final out = List<LyricLine>.of(lines);
  final unresolved = <VerifyQuestion>[];
  final notSung = <String>[];
  final covered = <int>{};
  final inserts = <int, List<_Ins>>{};
  var kept = 0, removed = 0, replaced = 0;

  for (final q in questions) {
    final i = q.lineIndex;
    if (i < 0 || i >= lines.length) {
      unresolved.add(q);
      continue;
    }
    final a = byQ[q];

    if (q.kind == VerifyKind.missingLine) {
      covered.add(q.refIndex);
      if (a == null || a.sung == null) {
        unresolved.add(q);
        continue;
      }
      if (a.sung == false) {
        notSung.add(q.text);
        continue;
      }
      final aiText = _cleanText(a.text ?? '');
      final start = a.absStartMs;
      if (aiText.isEmpty ||
          start == null ||
          start < q.startMs - _startSlackMs ||
          start > q.endMs + _startSlackMs) {
        unresolved.add(q);
        continue;
      }
      final g = guardProofreadLine(aiText, q.text);
      if (g.reverted) {
        unresolved.add(q);
        continue;
      }
      final text = _pickClean([g.text, aiText, q.text]);
      final k = _key(text);
      final dup = k == _key(lines[i].text) ||
          (i + 1 < lines.length && k == _key(lines[i + 1].text));
      if (k.isEmpty || dup) {
        unresolved.add(q);
        continue;
      }
      inserts.putIfAbsent(i, () => []).add(_Ins(q, start, text));
      continue;
    }

    // Loại B.
    if (a == null) {
      unresolved.add(q);
      continue;
    }
    final aiText = _cleanText(a.text ?? '');
    var version = a.version;
    if (version != 1 && version != 2) {
      if (aiText.isEmpty) {
        unresolved.add(q);
        continue;
      }
      final k = _key(aiText);
      version = k == _key(q.text) ? 1 : (k == _key(q.altText ?? '') ? 2 : 0);
    }
    if (version == 1) {
      kept += q.addedCount;
    } else if (version == 2) {
      out[i] = LyricLine(time: out[i].time, text: q.altText ?? out[i].text);
      removed += q.addedCount;
    } else {
      final current = out[i].text;
      final g = guardProofreadLine(current, aiText);
      if (g.reverted || g.text.trim().isEmpty) {
        unresolved.add(q);
        continue;
      }
      final text = g.text.trim();
      if (_key(text) == _key(current)) {
        kept += q.addedCount;
      } else if (lintLine(text).isNotEmpty && lintLine(current).isEmpty) {
        unresolved.add(q);
      } else {
        out[i] = LyricLine(time: out[i].time, text: text);
        replaced++;
      }
    }
  }

  // Dựng danh sách cuối: chèn câu mới với mốc đã kẹp.
  final result = <LyricLine>[];
  final insertedIdx = <int>{};
  for (var i = 0; i < out.length; i++) {
    result.add(out[i]);
    final ins = inserts[i];
    if (ins == null) continue;
    ins.sort((a, b) {
      final c = a.q.refIndex.compareTo(b.q.refIndex);
      return c != 0 ? c : a.desiredMs.compareTo(b.desiredMs);
    });
    final prev = out[i].time;
    final next = i + 1 < out.length ? out[i + 1].time : null;
    final k = ins.length;
    if (prev == null ||
        (i + 1 < out.length && next == null) ||
        (next != null &&
            next.inMilliseconds - prev.inMilliseconds < kVerifyMinGapMs * (k + 1))) {
      // Hai câu kề quá sát (hoặc thiếu mốc) để nhét thêm câu: không chèn.
      unresolved.addAll([for (final x in ins) x.q]);
      continue;
    }
    var last = prev.inMilliseconds;
    for (var j = 0; j < k; j++) {
      var t = ins[j].desiredMs;
      if (t < last + kVerifyMinGapMs) t = last + kVerifyMinGapMs;
      if (next != null) {
        final upper = next.inMilliseconds - kVerifyMinGapMs * (k - j);
        if (t > upper) t = upper;
      }
      last = t;
      insertedIdx.add(result.length);
      result.add(LyricLine(time: Duration(milliseconds: t), text: ins[j].text));
    }
  }

  return VerifyOutcome(
    lines: result,
    insertedIndexes: insertedIdx,
    keptWords: kept,
    removedWords: removed,
    replacedLines: replaced,
    notSung: notSung,
    unresolved: unresolved,
    coveredRefIndexes: covered,
  );
}
