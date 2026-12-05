import '../../../core/util/vi_normalize.dart';
import 'lrc_parser.dart';

/// Đại từ xưng hô không mơ hồ khi bỏ dấu (so trên chuỗi đã `foldVietnamese`).
const _pronounsFolded = {
  'anh', 'em', 'toi', 'ta', 'minh', 'nguoi', 'chang', 'nang', 'tao',
};

/// Đại từ dễ trùng với từ thường khi bỏ dấu (có/cô, mày/may, bà/ba...):
/// chỉ tính là đại từ khi chữ còn nguyên dấu.
const _pronounsAccented = {
  'cô', 'chị', 'mày', 'bạn', 'ông', 'bà', 'cậu', 'chú', 'bác',
};

bool _isPronoun(String core) {
  final lower = core.toLowerCase();
  return _pronounsAccented.contains(lower) ||
      _pronounsFolded.contains(foldVietnamese(lower));
}

/// Một "từ" của câu: phần chữ/số ([core]) và dấu câu dính hai đầu.
/// Dùng chung với `lyrics_reference_check.dart`.
class LyricToken {
  LyricToken(this.lead, this.core, this.trail) : key = foldVietnamese(core);
  final String lead;
  final String core;
  final String trail;
  final String key;
}

final _edgePunct = RegExp(r'^([^\p{L}\p{N}]*)(.*?)([^\p{L}\p{N}]*)$', unicode: true);

List<LyricToken> tokenizeLyric(String s) {
  final out = <LyricToken>[];
  for (final w in s.trim().split(RegExp(r'\s+'))) {
    if (w.isEmpty) continue;
    final m = _edgePunct.firstMatch(w)!;
    final core = m.group(2)!;
    if (core.isEmpty) continue; // token toàn dấu câu ("-", "...") bỏ qua
    out.add(LyricToken(m.group(1)!, core, m.group(3)!));
  }
  return out;
}

String _capitalize(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Đối chiếu câu [fixed] (AI sửa) với câu [heard] (AI nghe từ nhạc).
/// - Từ khác nhau sau khi bỏ dấu mà cả hai đều là đại từ xưng hô → trả về từ của [heard].
/// - Độ khớp < 0.5 → AI lấy nhầm câu, trả lại nguyên [heard] (`reverted`).
({String text, bool reverted, int restoredWords}) guardProofreadLine(
  String heard,
  String fixed,
) {
  final fixedTrim = fixed.trim();
  if (fixedTrim.isEmpty) {
    return (text: heard, reverted: false, restoredWords: 0);
  }
  final h = tokenizeLyric(heard);
  final f = tokenizeLyric(fixedTrim);
  if (h.isEmpty || f.isEmpty) {
    return (text: heard, reverted: false, restoredWords: 0);
  }

  // LCS có trọng số trên từ đã bỏ dấu: khớp từ thường nặng hơn khớp đại từ, để
  // khi hoán vị ("anh yêu em" / "em yêu anh") điểm neo là "yêu" chứ không phải đại từ.
  final n = h.length, m = f.length;
  final dp = List.generate(n + 1, (_) => List.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      final skip = dp[i + 1][j] >= dp[i][j + 1] ? dp[i + 1][j] : dp[i][j + 1];
      if (h[i].key == f[j].key) {
        final take = dp[i + 1][j + 1] + (_isPronoun(h[i].core) ? 1 : 2);
        dp[i][j] = take > skip ? take : skip;
      } else {
        dp[i][j] = skip;
      }
    }
  }

  // Khôi phục đại từ: chỉ ghép cặp trong các khoảng giữa hai điểm neo LCS
  // khi hai khoảng dài bằng nhau (ghép theo vị trí), tránh ghép nhầm.
  final restored = <int, LyricToken>{}; // chỉ số trong f -> từ của heard
  var matched = 0;
  var i = 0, j = 0;
  var gapI = 0, gapJ = 0; // đầu khoảng chưa khớp hiện tại
  void closeGap() {
    if (i - gapI == j - gapJ) {
      for (var k = 0; k < i - gapI; k++) {
        // Chỉ khi khác nhau sau khi bỏ dấu: cùng từ khác dấu là sửa chính tả, giữ bản sửa.
        if (h[gapI + k].key != f[gapJ + k].key &&
            _isPronoun(h[gapI + k].core) &&
            _isPronoun(f[gapJ + k].core)) {
          restored[gapJ + k] = h[gapI + k];
        }
      }
    }
  }

  while (i < n && j < m) {
    final eq = h[i].key == f[j].key;
    final w = _isPronoun(h[i].core) ? 1 : 2;
    if (eq && dp[i][j] == dp[i + 1][j + 1] + w) {
      closeGap();
      matched++;
      i++;
      j++;
      gapI = i;
      gapJ = j;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      i++;
    } else {
      j++;
    }
  }
  i = n;
  j = m;
  closeGap();

  final ratio = (matched + restored.length) / (n > m ? n : m);
  if (ratio < 0.5) {
    return (text: heard, reverted: true, restoredWords: 0);
  }
  if (restored.isEmpty) {
    return (text: fixedTrim, reverted: false, restoredWords: 0);
  }

  final words = <String>[];
  for (var k = 0; k < f.length; k++) {
    final r = restored[k];
    var core = r?.core ?? f[k].core;
    if (r != null && k == 0 && f[0].core[0] != f[0].core[0].toLowerCase()) {
      core = _capitalize(core); // giữ chữ hoa đầu câu
    }
    words.add('${f[k].lead}$core${f[k].trail}');
  }
  return (text: words.join(' '), reverted: false, restoredWords: restored.length);
}

/// Kết quả ghép lời đã sửa vào bản gốc.
class ProofreadMerge {
  const ProofreadMerge({
    required this.lines,
    required this.changedLines,
    required this.protectedWords,
    required this.revertedLines,
    required this.changes,
  });

  final List<LyricLine> lines;
  final int changedLines;
  final int protectedWords;
  final int revertedLines;
  final List<(String before, String after)> changes;
}

/// Ghép theo chỉ số: giữ nguyên số dòng, thứ tự và mốc thời gian của [original];
/// chỉ thay chữ khi [fixedByIndex] có câu hợp lệ cho chỉ số đó (đã qua [guardProofreadLine]).
ProofreadMerge mergeProofread(
  List<LyricLine> original,
  Map<int, String> fixedByIndex,
) {
  final lines = <LyricLine>[];
  final changes = <(String, String)>[];
  var protectedWords = 0;
  var reverted = 0;
  for (var i = 0; i < original.length; i++) {
    final o = original[i];
    final fixed = fixedByIndex[i];
    if (fixed == null || fixed.trim().isEmpty) {
      lines.add(o);
      continue;
    }
    final g = guardProofreadLine(o.text, fixed);
    protectedWords += g.restoredWords;
    if (g.reverted) reverted++;
    final text = g.text.trim();
    if (text != o.text.trim()) changes.add((o.text, text));
    lines.add(LyricLine(time: o.time, text: text));
  }
  return ProofreadMerge(
    lines: lines,
    changedLines: changes.length,
    protectedWords: protectedWords,
    revertedLines: reverted,
    changes: changes,
  );
}
