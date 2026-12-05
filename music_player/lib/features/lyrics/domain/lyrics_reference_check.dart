import '../../../core/util/vi_normalize.dart';
import 'lrc_parser.dart';
import 'lyrics_proofread_guard.dart';

/// Độ khớp tối thiểu (số từ khớp / số từ dài hơn, sau bỏ dấu) để coi một câu lời
/// là cùng câu với một câu LRC.
const double kRefMatchThreshold = 0.6;

/// Một khoảng thiếu chỉ được chèn khi có tối đa chừng này từ LRC.
const int _maxInsertWords = 3;

/// Khi ưu tiên câu LRC "ngay sau câu khớp trước", cho phép điểm thấp hơn câu tốt nhất tối đa chừng này.
const double _orderPreferenceMargin = 0.1;

/// Kết quả khớp một câu lời với câu LRC.
class ReferenceMatch {
  const ReferenceMatch(this.start, {this.span = 1, this.partial = false});

  /// Chỉ số câu LRC đầu tiên.
  final int start;

  /// Số câu LRC liền kề được ghép lại (2 khi một câu lời gộp hai câu LRC).
  final int span;

  /// `true` khi câu lời chỉ là MỘT PHẦN của câu LRC (câu LRC bị tách thành 2 câu lời).
  final bool partial;

  int get end => start + span - 1;
}

// ---------------------------------------------------------------------------
// Độ khớp & căn từ
// ---------------------------------------------------------------------------

List<String> _collapsed(List<LyricToken> t) {
  final out = <String>[];
  for (final k in t) {
    if (out.isEmpty || out.last != k.key) out.add(k.key);
  }
  return out;
}

int _lcsLen(List<String> a, List<String> b) {
  if (a.isEmpty || b.isEmpty) return 0;
  var prev = List.filled(b.length + 1, 0);
  for (var i = 1; i <= a.length; i++) {
    final cur = List.filled(b.length + 1, 0);
    for (var j = 1; j <= b.length; j++) {
      cur[j] = a[i - 1] == b[j - 1]
          ? prev[j - 1] + 1
          : (prev[j] > cur[j - 1] ? prev[j] : cur[j - 1]);
    }
    prev = cur;
  }
  return prev[b.length];
}

/// Độ giống hai câu: LCS trên từ đã bỏ dấu / số từ của câu dài hơn. Từ láy liền kề
/// ("mãi mãi") được gộp thành một khi tính để câu thiếu một nửa từ láy vẫn khớp.
double _similarity(List<LyricToken> a, List<LyricToken> b) {
  final ca = _collapsed(a), cb = _collapsed(b);
  if (ca.isEmpty || cb.isEmpty) return 0;
  final longer = ca.length > cb.length ? ca.length : cb.length;
  return _lcsLen(ca, cb) / longer;
}

/// Căn LCS (không gộp láy): trả các cặp (chỉ số h, chỉ số r) tăng dần.
List<(int, int)> _align(List<LyricToken> h, List<LyricToken> r) {
  final n = h.length, m = r.length;
  final dp = List.generate(n + 1, (_) => List.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      final skip = dp[i + 1][j] >= dp[i][j + 1] ? dp[i + 1][j] : dp[i][j + 1];
      dp[i][j] = h[i].key == r[j].key && dp[i + 1][j + 1] + 1 > skip
          ? dp[i + 1][j + 1] + 1
          : skip;
    }
  }
  final out = <(int, int)>[];
  var i = 0, j = 0;
  while (i < n && j < m) {
    if (h[i].key == r[j].key && dp[i][j] == dp[i + 1][j + 1] + 1) {
      out.add((i, j));
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      i++;
    } else {
      j++;
    }
  }
  return out;
}

// ---------------------------------------------------------------------------
// 9.2a Khớp câu lời với câu LRC
// ---------------------------------------------------------------------------

class _Cand {
  const _Cand(this.start, this.span, this.sim);
  final int start;
  final int span;
  final double sim;
}

/// Chọn ứng viên: ưu tiên câu LRC ngay sau câu khớp trước ([expected]) nếu điểm không
/// thua câu tốt nhất quá [_orderPreferenceMargin]; ngược lại lấy điểm cao nhất, hoà thì
/// gần [expected] nhất và ưu tiên ứng viên đơn.
_Cand? _pick(List<_Cand> cands, int expected) {
  final ok = cands.where((c) => c.sim >= kRefMatchThreshold).toList();
  if (ok.isEmpty) return null;
  final best = ok.map((c) => c.sim).reduce((a, b) => a > b ? a : b);
  final atExpected = ok
      .where((c) => c.start == expected && c.sim >= best - _orderPreferenceMargin)
      .toList()
    ..sort((a, b) {
      final bySim = b.sim.compareTo(a.sim);
      return bySim != 0 ? bySim : a.span.compareTo(b.span);
    });
  if (atExpected.isNotEmpty) return atExpected.first;
  final top = ok.where((c) => c.sim >= best - 1e-9).toList()
    ..sort((a, b) {
      final byDist = (a.start - expected).abs().compareTo((b.start - expected).abs());
      return byDist != 0 ? byDist : a.span.compareTo(b.span);
    });
  return top.first;
}

/// Khớp từng câu lời với câu LRC (kèm thông tin ghép/tách dòng). Ứng viên của mỗi câu lời:
/// - từng câu LRC đơn lẻ;
/// - 2 câu LRC liền kề ghép lại (LRC ngắt dòng ngắn hơn bản lời);
/// - câu LRC đơn khi ghép với câu lời kế tiếp mới khớp (một câu LRC bị tách thành 2 câu
///   lời): cả hai câu lời cùng khớp câu LRC đó và được đánh dấu `partial`.
/// Cho phép một câu LRC được khớp nhiều lần (điệp khúc hát lại).
List<ReferenceMatch?> matchReferenceSpans(
  List<LyricLine> lines,
  List<String> refLines,
) {
  final refs = [for (final r in refLines) tokenizeLyric(r)];
  final joined = <List<LyricToken>?>[
    for (var k = 0; k < refs.length; k++)
      k + 1 < refs.length ? [...refs[k], ...refs[k + 1]] : null,
  ];
  final toks = [for (final l in lines) tokenizeLyric(l.text)];
  final out = List<ReferenceMatch?>.filled(lines.length, null);
  var prevEnd = -1;

  for (var i = 0; i < lines.length; i++) {
    if (toks[i].isEmpty) continue;
    final expected = prevEnd + 1;
    final cands = <_Cand>[
      for (var k = 0; k < refs.length; k++)
        if (refs[k].isNotEmpty) _Cand(k, 1, _similarity(toks[i], refs[k])),
      for (var k = 0; k < refs.length; k++)
        if (joined[k] != null && refs[k].isNotEmpty && refs[k + 1].isNotEmpty)
          _Cand(k, 2, _similarity(toks[i], joined[k]!)),
    ];
    final chosen = _pick(cands, expected);

    // Một câu LRC bị tách thành 2 câu lời: ghép với câu lời kế tiếp phải khớp tốt hơn rõ rệt.
    if (i + 1 < lines.length && toks[i + 1].isNotEmpty) {
      final both = [...toks[i], ...toks[i + 1]];
      final splitCands = <_Cand>[
        for (var k = 0; k < refs.length; k++)
          if (refs[k].isNotEmpty) _Cand(k, 1, _similarity(both, refs[k])),
      ];
      final split = _pick(splitCands, expected);
      if (split != null && split.sim > (chosen?.sim ?? 0) + 0.05) {
        out[i] = ReferenceMatch(split.start, partial: true);
        out[i + 1] = ReferenceMatch(split.start, partial: true);
        prevEnd = split.start;
        i++;
        continue;
      }
    }

    if (chosen != null) {
      out[i] = ReferenceMatch(chosen.start, span: chosen.span);
      prevEnd = chosen.start + chosen.span - 1;
    }
  }
  return out;
}

/// Mỗi câu lời -> chỉ số câu LRC khớp nhất (hoặc `null`). Xem [matchReferenceSpans].
List<int?> matchReferenceLines(List<LyricLine> lines, List<String> refLines) =>
    [for (final m in matchReferenceSpans(lines, refLines)) m?.start];

// ---------------------------------------------------------------------------
// 9.2b Bổ sung từ thiếu trong một câu
// ---------------------------------------------------------------------------

typedef FillResult = ({String text, List<String> added, List<int> addedIndexes});

String _capitalize(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
String _lowerFirst(String s) => s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);
bool _isUpperFirst(String s) => s.isNotEmpty && s[0] != s[0].toLowerCase();

/// Bổ sung từ LRC bị thiếu vào [line]. Chỉ chèn khi mọi từ của [line] đều tìm thấy theo
/// đúng thứ tự trong [refLine] (câu lời là "tập con" của câu LRC) và phía lời RỖNG hoàn toàn
/// ở khoảng chưa khớp có 1-3 từ LRC. Nếu câu lời có từ không có trong LRC (đại từ khác,
/// từ khác hẳn) thì không đụng gì: ưu tiên không chèn sai hơn chèn đủ.
///
/// [interiorOnly]: chỉ chèn giữa các từ đã khớp (không chèn đầu/cuối câu) và bỏ qua
/// ngưỡng độ khớp (người gọi đã xác định câu lời là một phần của [refLine]).
FillResult fillMissingWords(
  String line,
  String refLine, {
  bool interiorOnly = false,
}) {
  final unchanged = (text: line, added: const <String>[], addedIndexes: const <int>[]);
  final h = tokenizeLyric(line);
  final r = tokenizeLyric(refLine);
  if (h.isEmpty || r.isEmpty) return unchanged;
  if (!interiorOnly && _similarity(h, r) < kRefMatchThreshold) return unchanged;
  final pairs = _align(h, r);
  if (pairs.length != h.length) return unchanged;

  // Điểm chèn: trước từ h[k] (k = 0..n, n = cuối câu) -> các từ LRC cần chèn.
  final inserts = <int, List<LyricToken>>{};
  var prevR = 0;
  for (var k = 0; k <= h.length; k++) {
    final nextR = k < h.length ? pairs[k].$2 : r.length;
    final gap = nextR - prevR;
    final edge = k == 0 || k == h.length;
    if (gap >= 1 && gap <= _maxInsertWords && !(interiorOnly && edge)) {
      inserts[k] = r.sublist(prevR, nextR);
    }
    if (k < h.length) prevR = nextR + 1;
  }
  if (inserts.isEmpty) return unchanged;

  final hCap = _isUpperFirst(h[0].core);
  // Chữ hoa đầu câu: từ chèn lên đầu mang chữ hoa, từ cũ hạ xuống (trừ khi LRC cũng viết hoa nó).
  var demoteFirst = false;
  if (inserts.containsKey(0) && hCap && !_isUpperFirst(r[pairs[0].$2].core)) {
    demoteFirst = true;
  }

  final words = <String>[];
  final addedWords = <String>[];
  final addedIdx = <int>[];
  for (var k = 0; k <= h.length; k++) {
    final ins = inserts[k];
    if (ins != null) {
      for (var q = 0; q < ins.length; q++) {
        var core = ins[q].core;
        if (k == 0 && q == 0) core = hCap ? _capitalize(core) : _lowerFirst(core);
        var text = core;
        if (k == 0 && q == 0) text = '${h[0].lead}$text';
        if (k == h.length && q == ins.length - 1) text = '$text${h[k - 1].trail}';
        addedIdx.add(words.length);
        addedWords.add(ins[q].core);
        words.add(text);
      }
    }
    if (k < h.length) {
      var core = h[k].core;
      if (k == 0 && demoteFirst) core = _lowerFirst(core);
      final lead = (k == 0 && inserts.containsKey(0)) ? '' : h[k].lead;
      final trail = (k == h.length - 1 && inserts.containsKey(h.length)) ? '' : h[k].trail;
      words.add('$lead$core$trail');
    }
  }
  return (text: words.join(' '), added: addedWords, addedIndexes: addedIdx);
}

// ---------------------------------------------------------------------------
// 9.2c Câu LRC nghi thiếu
// ---------------------------------------------------------------------------

/// Câu LRC nằm giữa câu lời [afterLineIndex] và câu lời kế tiếp nhưng không câu lời nào khớp.
/// Chỉ để BÁO (không tự chèn): bản cover có thể bỏ đoạn, và code không biết mốc thời gian thật.
class MissingRefLine {
  const MissingRefLine({
    required this.afterLineIndex,
    required this.refIndex,
    required this.text,
    this.from,
    this.to,
  });

  final int afterLineIndex;
  final int refIndex;
  final String text;

  /// Mốc của hai câu lời kẹp hai bên (null nếu lời không có mốc).
  final Duration? from;
  final Duration? to;
}

List<MissingRefLine> findMissingLines(
  List<LyricLine> lines,
  List<ReferenceMatch?> matches,
  List<String> refLines,
) {
  final covered = <int>{
    for (final m in matches)
      if (m != null)
        for (var k = m.start; k <= m.end; k++) k,
  };
  final out = <MissingRefLine>[];
  for (var i = 0; i + 1 < lines.length; i++) {
    final a = matches[i], b = matches[i + 1];
    if (a == null || b == null) continue;
    for (var k = a.end + 1; k < b.start; k++) {
      if (covered.contains(k) || tokenizeLyric(refLines[k]).isEmpty) continue;
      out.add(MissingRefLine(
        afterLineIndex: i,
        refIndex: k,
        text: refLines[k],
        from: lines[i].time,
        to: lines[i + 1].time,
      ));
    }
  }
  return out;
}

// ---------------------------------------------------------------------------
// 9.2d Đối chiếu cả bài
// ---------------------------------------------------------------------------

/// Một câu được bổ sung từ; [addedIndexes] là chỉ số từ (tách theo khoảng trắng) trong [after].
class ReferenceAddition {
  const ReferenceAddition({
    required this.lineIndex,
    required this.before,
    required this.after,
    required this.added,
    required this.addedIndexes,
  });

  final int lineIndex;
  final String before;
  final String after;
  final List<String> added;
  final List<int> addedIndexes;
}

class ReferenceCheckResult {
  const ReferenceCheckResult({
    required this.lines,
    this.additions = const [],
    this.missing = const [],
    this.unmatchedRefLines = const [],
  });

  /// Số dòng và mốc thời gian giữ nguyên so với đầu vào; chỉ chữ có thể thêm từ.
  final List<LyricLine> lines;
  final List<ReferenceAddition> additions;

  /// Câu LRC nghi thiếu (nằm giữa hai câu lời khớp liên tiếp). Chỉ báo.
  final List<MissingRefLine> missing;

  /// Câu LRC còn lại không câu lời nào khớp (không nằm trong [missing]). Chỉ báo.
  final List<String> unmatchedRefLines;

  int get addedWordCount => additions.fold(0, (s, a) => s + a.added.length);
}

bool _startsWithKeys(List<LyricToken> t, List<String> keys) {
  if (keys.isEmpty || t.length < keys.length) return false;
  for (var i = 0; i < keys.length; i++) {
    if (t[i].key != keys[i]) return false;
  }
  return true;
}

bool _endsWithKeys(List<LyricToken> t, List<String> keys) {
  if (keys.isEmpty || t.length < keys.length) return false;
  final off = t.length - keys.length;
  for (var i = 0; i < keys.length; i++) {
    if (t[off + i].key != keys[i]) return false;
  }
  return true;
}

/// Đối chiếu lời với bản LRC thuần [refPlain]: bổ sung từ thiếu, báo câu LRC nghi thiếu.
ReferenceCheckResult referenceCheck(List<LyricLine> lines, List<String> refPlain) {
  final matches = matchReferenceSpans(lines, refPlain);
  final out = List<LyricLine>.of(lines);
  final additions = <ReferenceAddition>[];

  for (var i = 0; i < lines.length; i++) {
    final m = matches[i];
    if (m == null) continue;
    final refText = [for (var k = m.start; k <= m.end; k++) refPlain[k]].join(' ');
    final r = fillMissingWords(lines[i].text, refText, interiorOnly: m.partial);
    if (r.added.isEmpty) continue;

    // Từ định chèn mà câu lời kề bên đã có (câu LRC bị chia cho hai dòng) -> bỏ qua, tránh lặp.
    final t = tokenizeLyric(r.text);
    final keys = [for (final idx in r.addedIndexes) foldVietnamese(t[idx].core)];
    final atEnd = r.addedIndexes.isNotEmpty && r.addedIndexes.last == t.length - 1;
    final atStart = r.addedIndexes.isNotEmpty && r.addedIndexes.first == 0;
    if (atEnd &&
        i + 1 < lines.length &&
        _startsWithKeys(tokenizeLyric(lines[i + 1].text), keys)) {
      continue;
    }
    if (atStart &&
        i > 0 &&
        _endsWithKeys(tokenizeLyric(lines[i - 1].text), keys)) {
      continue;
    }

    out[i] = LyricLine(time: lines[i].time, text: r.text);
    additions.add(ReferenceAddition(
      lineIndex: i,
      before: lines[i].text,
      after: r.text,
      added: r.added,
      addedIndexes: r.addedIndexes,
    ));
  }

  final missing = findMissingLines(lines, matches, refPlain);
  final covered = <int>{
    for (final m in matches)
      if (m != null)
        for (var k = m.start; k <= m.end; k++) k,
  };
  final missingIdx = {for (final x in missing) x.refIndex};
  final unmatched = <String>[
    for (var k = 0; k < refPlain.length; k++)
      if (!covered.contains(k) &&
          !missingIdx.contains(k) &&
          tokenizeLyric(refPlain[k]).isNotEmpty)
        refPlain[k],
  ];
  return ReferenceCheckResult(
    lines: out,
    additions: additions,
    missing: missing,
    unmatchedRefLines: unmatched,
  );
}
