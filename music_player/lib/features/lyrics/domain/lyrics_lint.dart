import '../../../core/util/vi_normalize.dart';
import 'lrc_parser.dart';

// ---------------------------------------------------------------------------
// Kiểm tra âm tiết tiếng Việt
// ---------------------------------------------------------------------------

/// Mỗi hàng: nguyên âm gốc (kèm dấu mũ/móc) rồi 5 dấu thanh theo thứ tự
/// huyền, sắc, hỏi, ngã, nặng. Vị trí trong hàng = mã thanh (0 = ngang).
const _toneRows = [
  'aàáảãạ', 'ăằắẳẵặ', 'âầấẩẫậ', 'eèéẻẽẹ', 'êềếểễệ', 'iìíỉĩị',
  'oòóỏõọ', 'ôồốổỗộ', 'ơờớởỡợ', 'uùúủũụ', 'ưừứửữự', 'yỳýỷỹỵ',
];

const _toneSac = 2;
const _toneNang = 5;

final Map<int, (String base, int tone)> _toneMap = {
  for (final row in _toneRows)
    for (var t = 0; t < row.runes.length; t++)
      row.runes.elementAt(t): (String.fromCharCode(row.runes.first), t),
};

const _initials = [
  'ngh', 'ch', 'gh', 'gi', 'kh', 'ng', 'nh', 'ph', 'qu', 'th', 'tr',
  'b', 'c', 'd', 'đ', 'g', 'h', 'k', 'l', 'm', 'n', 'p', 'r', 's', 't', 'v', 'x',
];

/// Vần (nguyên âm đơn/đôi/ba, đã gồm bán nguyên âm cuối như ai, ao, ươi...)
/// -> các âm cuối cho phép. Chủ ý rộng tay: thà bỏ sót còn hơn báo nhầm.
const _rimes = <String, List<String>>{
  'a': ['', 'c', 'ch', 'm', 'n', 'ng', 'nh', 'p', 't'],
  'ă': ['c', 'm', 'n', 'ng', 'p', 't'],
  'â': ['c', 'm', 'n', 'ng', 'p', 't'],
  'e': ['', 'c', 'ch', 'm', 'n', 'ng', 'p', 't'],
  'ê': ['', 'ch', 'm', 'n', 'nh', 'p', 't'],
  'i': ['', 'ch', 'm', 'n', 'nh', 'p', 't'],
  'o': ['', 'c', 'm', 'n', 'ng', 'p', 't'],
  'ô': ['', 'c', 'm', 'n', 'ng', 'p', 't'],
  'ơ': ['', 'm', 'n', 'p', 't'],
  'u': ['', 'c', 'm', 'n', 'ng', 'p', 't'],
  'ư': ['', 'c', 'm', 'ng', 't'],
  'y': [''],
  'ai': [''], 'ao': [''], 'au': [''], 'ay': [''], 'âu': [''], 'ây': [''],
  'eo': [''], 'êu': [''], 'iu': [''], 'oi': [''], 'ôi': [''], 'ơi': [''],
  'ui': [''], 'ưi': [''], 'ưu': [''], 'ia': [''], 'ua': [''], 'ưa': [''],
  'iê': ['c', 'm', 'n', 'ng', 'p', 't'],
  'yê': ['m', 'n', 't'],
  'iêu': [''], 'yêu': [''],
  'oa': ['', 'c', 'ch', 'n', 'ng', 'nh', 't'],
  'oă': ['c', 'm', 'n', 'ng', 't'],
  'oe': ['', 'n', 't'],
  'oai': [''], 'oay': [''], 'oeo': [''],
  'uâ': ['n', 'ng', 't'],
  'uây': [''],
  'uê': ['', 'ch', 'nh'],
  'uô': ['c', 'm', 'n', 'ng', 't'],
  'uôi': [''],
  'uơ': [''],
  'uy': ['', 'ch', 'n', 'nh', 'p', 't'],
  'uya': [''], 'uyu': [''],
  'uyê': ['n', 't'],
  'ươ': ['c', 'm', 'n', 'ng', 'p', 't'],
  'ươi': [''], 'ươu': [''],
};

/// Bản "bỏ dấu" của [_rimes] để kiểm tra từ ASCII (không biết dấu mũ/móc nào).
final Map<String, Set<String>> _foldedRimes = () {
  final out = <String, Set<String>>{};
  _rimes.forEach((k, codas) {
    out.putIfAbsent(foldVietnamese(k), () => <String>{}).addAll(codas);
  });
  return out;
}();

final Map<String, Set<String>> _rimeSets = {
  for (final e in _rimes.entries) e.key: e.value.toSet(),
};

const _stopCodas = {'c', 'ch', 'p', 't'};

bool _rimeOk(String rime, bool folded, int tone) {
  final table = folded ? _foldedRimes : _rimeSets;
  for (final e in table.entries) {
    if (!rime.startsWith(e.key)) continue;
    final coda = rime.substring(e.key.length);
    if (!e.value.contains(coda)) continue;
    // Vần tắc (c/ch/p/t) chỉ đi với thanh sắc hoặc nặng.
    if (!folded && _stopCodas.contains(coda) && tone != _toneSac && tone != _toneNang) {
      continue;
    }
    return true;
  }
  return false;
}

bool _orthographyOk(String init, String rime, bool folded) {
  if (rime.isEmpty) return false;
  final first = rime[0];
  final soft = folded ? 'ieyy' : 'iêey';
  final isSoft = soft.contains(first);
  switch (init) {
    case 'k':
      return isSoft;
    case 'gh':
    case 'ngh':
      return isSoft && first != 'y';
    case 'c':
    case 'ng':
      return !isSoft;
    case 'g':
      // "gi" + vần có thể được tách thành g + i...: chấp nhận i; chặn e/ê/y.
      return first != 'e' && first != 'ê' && first != 'y';
  }
  return true;
}

bool _validAs(String init, String rime, bool folded, int tone) {
  if (!_orthographyOk(init, rime, folded)) return false;
  // "iê" cần phụ âm đầu (không có thì viết "yê"); "yê" chỉ đứng sau rỗng/qu.
  final iee = folded ? 'ie' : 'iê';
  final yee = folded ? 'ye' : 'yê';
  if (init.isEmpty && rime.startsWith(iee) && !rime.startsWith('${iee}u')) {
    return false;
  }
  if (init.isNotEmpty && init != 'qu' && rime.startsWith(yee)) return false;
  return _rimeOk(rime, folded, tone);
}

/// Âm tiết tiếng Việt hợp lệ (không phân biệt hoa thường)? Từ ASCII thuần được
/// xem như tiếng Việt viết không dấu: chỉ kiểm tra cấu trúc phụ âm + vần, bỏ qua thanh.
bool isValidVietnameseSyllable(String word) {
  final lower = word.toLowerCase();
  if (lower.isEmpty) return false;

  final sb = StringBuffer();
  var tone = 0;
  var accented = false;
  for (final r in lower.runes) {
    final m = _toneMap[r];
    if (m != null) {
      if (m.$2 != 0) {
        if (tone != 0) return false; // hai dấu thanh trong một từ
        tone = m.$2;
        accented = true;
      } else if (r > 127) {
        accented = true; // ă â ê ô ơ ư
      }
      sb.write(m.$1);
    } else if (r == 0x111) {
      sb.write('đ');
      accented = true;
    } else if (r >= 0x61 && r <= 0x7a) {
      sb.writeCharCode(r);
    } else {
      return false;
    }
  }
  final base = sb.toString();
  final folded = !accented;

  for (final init in ['', ..._initials]) {
    if (!base.startsWith(init)) continue;
    final rime = base.substring(init.length);
    if (_validAs(init, rime, folded, tone)) return true;
    // "qu" + vần: u thuộc phụ âm đầu, nhưng "quỳnh", "quyết" cần tách u vào vần uy/uyê.
    if (init == 'qu' && _rimeOk('u$rime', folded, tone)) return true;
  }
  return false;
}

// ---------------------------------------------------------------------------
// Lint câu hát
// ---------------------------------------------------------------------------

enum LyricIssueKind { repeatedWord, invalidSyllable }

class LyricIssue {
  const LyricIssue({
    required this.kind,
    required this.wordIndex,
    required this.word,
  });

  final LyricIssueKind kind;

  /// Chỉ số từ trong câu (đếm theo từ tách bằng khoảng trắng, bỏ token toàn dấu câu).
  final int wordIndex;
  final String word;

  @override
  String toString() => '${kind.name}#$wordIndex($word)';
}

/// Các vấn đề của một dòng lời.
class LineIssues {
  const LineIssues({
    required this.lineIndex,
    required this.text,
    required this.issues,
  });

  final int lineIndex;
  final String text;
  final List<LyricIssue> issues;
}

/// Từ lặp liền kề hợp lệ (so trên chuỗi đã bỏ dấu): láy/điệp thường gặp, từ đệm
/// và tiếng reo. Lặp ≥ 3 lần ("la la la") luôn được bỏ qua.
const _allowedRepeats = {
  'mai', 'dan', 'xa', 'hoai', 'tung', 'nhe', 'cham', 'la', 'na', 'oi', 'o',
  'u', 'ua', 'a', 'ru', 'ha', 'hi', 'he', 'ho', 'di', 'thoi', 'dung', 'khong',
  'vang', 'roi', 'nay', 'da', 'do', 'ri', 'ra', 'lo', 'lu', 'lung', 'nhan',
  'ngay', 'dem', 'lanh', 'long', 'rung', 'bap', 'tap', 'sa', 'ta', 'tinh',
};

/// Từ tiếng Anh/tiếng đệm quốc tế hay gặp trong lời bài hát: không bao giờ báo
/// lặp hay báo sai chính tả (đã hạ chữ thường).
const _englishCommon = {
  'oh', 'ooh', 'ah', 'aah', 'uh', 'huh', 'yeah', 'yea', 'yeh', 'hey', 'hay',
  'ayy', 'ay', 'woo', 'whoa', 'wow', 'hmm', 'mm', 'mmm', 'na', 'nah', 'la',
  'baby', 'babe', 'love', 'you', 'your', 'me', 'my', 'mine', 'i', 'im', "i'm",
  'we', 'us', 'he', 'she', 'it', 'they', 'the', 'a', 'an', 'and', 'or', 'but',
  'so', 'to', 'of', 'in', 'on', 'at', 'for', 'with', 'from', 'by', 'up', 'down',
  'no', 'not', 'yes', 'go', 'going', 'gone', 'come', 'came', 'get', 'got',
  'be', 'is', 'are', 'was', 'were', 'am', 'do', 'did', 'don', 'dont', 'can',
  'will', 'just', 'now', 'then', 'here', 'there', 'when', 'where', 'what',
  'why', 'how', 'who', 'all', 'one', 'two', 'night', 'day', 'time', 'life',
  'heart', 'feel', 'know', 'want', 'need', 'say', 'see', 'look', 'let', 'make',
  'take', 'give', 'tell', 'call', 'run', 'fall', 'fly', 'dance', 'sing', 'song',
  'tonight', 'forever', 'never', 'ever', 'always', 'again', 'away', 'back',
  'light', 'dark', 'fire', 'rain', 'sun', 'moon', 'sky', 'star', 'stars',
  'dream', 'dreams', 'sweet', 'honey', 'girl', 'boy', 'man', 'woman', 'mama',
  'papa', 'yo', 'ok', 'okay', 'bang', 'boom', 'sha', 'doo', 'da', 're',
  'mi', 'fa', 'sol', 'si', 'ba', 'bye', 'hello', 'hi', 'oi', 'ow', 'ha', 'ho',
  'hoo', 'ooo', 'oooh', 'aye', 'eh', 'ey', 'uhh', 'ohh', 'ahh', 'yeahh',
  'café',
};

/// Ký tự đặc thù tiếng Việt (dấu thanh, ă â ê ô ơ ư đ).
bool _hasVietnameseMarks(String lower) =>
    lower.runes.any((r) => r > 127 && (_toneMap[r] != null || r == 0x111));

/// Từ ASCII hỏng chỉ bị báo khi mở đầu bằng cụm phụ âm mà tiếng Anh gần như
/// không dùng ở đầu từ (nh, ngh, ng, kh) — nghi là tiếng Việt gõ thiếu/sai.
final _vnOnlyStart = RegExp(r'^(ngh|ng|nh|kh)');

final _edgePunct = RegExp(r'^[^\p{L}\p{N}]*(.*?)[^\p{L}\p{N}]*$', unicode: true);
final _pureLetters = RegExp(r'^\p{L}+$', unicode: true);
final _combining = RegExp('[̀-ͯ]');

/// Các từ (đã bỏ dấu) mà bản tham khảo có lặp liền kề đúng 2 lần ("mãi mãi"):
/// truyền vào [lintLine] để không coi là lặp do nghe vấp.
Set<String> repeatedPairsIn(List<String> referenceLines) {
  final out = <String>{};
  for (final line in referenceLines) {
    final keys = [
      for (final raw in line.trim().split(RegExp(r'\s+')))
        if ((_edgePunct.firstMatch(raw)?.group(1) ?? '').isNotEmpty)
          foldVietnamese(_edgePunct.firstMatch(raw)!.group(1)!),
    ];
    for (var i = 0; i + 1 < keys.length; i++) {
      if (keys[i] == keys[i + 1]) out.add(keys[i]);
    }
  }
  return out;
}

/// Phát hiện từ lặp liền kề và âm tiết nghi sai trong một câu hát.
/// [allowedRepeats]: từ (đã bỏ dấu) được phép lặp vì bản LRC cũng lặp.
List<LyricIssue> lintLine(String text, {Set<String> allowedRepeats = const {}}) {
  final words = <String>[];
  for (final raw in text.trim().split(RegExp(r'\s+'))) {
    final core = _edgePunct.firstMatch(raw)?.group(1) ?? '';
    if (core.isNotEmpty) words.add(core);
  }

  final issues = <LyricIssue>[];

  // Từ lặp liền kề: xét từng cụm lặp liên tiếp.
  var i = 0;
  while (i < words.length) {
    final key = foldVietnamese(words[i]);
    var j = i + 1;
    while (j < words.length && foldVietnamese(words[j]) == key) {
      j++;
    }
    final run = j - i;
    if (run == 2 &&
        !_allowedRepeats.contains(key) &&
        !allowedRepeats.contains(key) &&
        !_englishCommon.contains(key)) {
      issues.add(LyricIssue(
        kind: LyricIssueKind.repeatedWord,
        wordIndex: i + 1,
        word: words[i + 1],
      ));
    }
    i = j;
  }

  // Âm tiết nghi sai.
  for (var k = 0; k < words.length; k++) {
    final w = words[k];
    if (!_pureLetters.hasMatch(w) || _combining.hasMatch(w)) continue;
    final lower = w.toLowerCase();
    if (_englishCommon.contains(lower)) continue;
    if (isValidVietnameseSyllable(lower)) continue;
    if (_hasVietnameseMarks(lower)) {
      issues.add(LyricIssue(
        kind: LyricIssueKind.invalidSyllable,
        wordIndex: k,
        word: w,
      ));
      continue;
    }
    // ASCII thuần: bỏ qua tên riêng viết hoa giữa câu và từ không giống tiếng Việt.
    final isMidCap = k > 0 && w[0] != lower[0];
    if (!isMidCap && _vnOnlyStart.hasMatch(lower)) {
      issues.add(LyricIssue(
        kind: LyricIssueKind.invalidSyllable,
        wordIndex: k,
        word: w,
      ));
    }
  }
  issues.sort((a, b) => a.wordIndex.compareTo(b.wordIndex));
  return issues;
}

/// Lint cả bài; chỉ trả các dòng có vấn đề.
List<LineIssues> lintLines(
  List<LyricLine> lines, {
  Set<String> allowedRepeats = const {},
}) {
  final out = <LineIssues>[];
  for (var i = 0; i < lines.length; i++) {
    final issues = lintLine(lines[i].text, allowedRepeats: allowedRepeats);
    if (issues.isNotEmpty) {
      out.add(LineIssues(lineIndex: i, text: lines[i].text, issues: issues));
    }
  }
  return out;
}

// ---------------------------------------------------------------------------
// Bỏ dòng trùng do ghép đoạn
// ---------------------------------------------------------------------------

final _nonAlnum = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

/// Bỏ dòng liền kề có chữ giống hệt (bỏ dấu, bỏ dấu câu) và mốc cách dòng giữ lại
/// < [maxGap]: thường do câu vắt qua mốc cắt đoạn xuất hiện ở cả hai đoạn.
/// Dòng một từ ("Ooh", "Yeah") và dòng không có mốc thời gian được giữ nguyên.
///
/// [boundaries]: các mốc cắt đoạn. Khi truyền vào, chỉ bỏ cặp trùng nằm quanh một mốc
/// cắt (trong khoảng ±[maxGap]) — câu điệp hát nhanh liên tiếp ở chỗ khác được giữ.
List<LyricLine> dedupeAdjacentLines(
  List<LyricLine> lines, {
  Duration maxGap = const Duration(seconds: 4),
  List<Duration>? boundaries,
}) {
  bool nearBoundary(Duration a, Duration b) =>
      boundaries == null ||
      boundaries.any((x) => x >= a - maxGap && x <= b + maxGap);

  final out = <LyricLine>[];
  String? prevKey;
  for (final line in lines) {
    final key = foldVietnamese(line.text).replaceAll(_nonAlnum, ' ').trim();
    final prev = out.isEmpty ? null : out.last;
    final dup = prev != null &&
        prevKey == key &&
        key.contains(' ') &&
        prev.time != null &&
        line.time != null &&
        (line.time! - prev.time!).abs() < maxGap &&
        nearBoundary(prev.time!, line.time!);
    if (!dup) {
      out.add(line);
      prevKey = key;
    }
  }
  return out;
}
