import '../../domain/simulator/combat_engine.dart';
import 'text_normalizer.dart';

/// Danh sách từ điển tên Tướng chuẩn (tiếng Việt) phục vụ đối chiếu OCR & gợi ý mapping.
final Set<String> kKnownGeneralDictionary = {
  ...kSimGenerals.keys,
  // Các tướng phổ biến khác trong game (dù chưa có chỉ số mô phỏng)
  'Hoàng Cái',
  'Tôn Quyền',
  'Tào Nhân',
  'Hạ Hầu Đôn',
  'Quách Gia',
  'Tư Mã Ý',
  'Trương Liêu',
  'Triệu Vân',
  'Mã Vân Lộc',
  'Lục Tốn',
  'Cam Ninh',
  'Tiểu Kiều',
  'Đổng Trác',
  'Giả Hủ',
  'Tả Từ',
  'Trương Giác',
  'Chân Lạc',
  'Hoa Hùng',
  'Hứa Chử',
  'Trương Cáp',
  'Châu Thái',
  'Lăng Thống',
  'Trình Phổ',
  'Ngu Phiên',
  'Điền Phong',
  'Pháp Chính',
  'Bàng Thống',
  'Ngụy Diên',
  'Khương Duy',
  'Lưu Diệp',
  'Hứa Du',
  'Trần Cung',
  'Cao Thuận',
  'Tuân Du',
  'Trương Bảo',
  'Trương Chiêu',
  'Trương Hoành',
  'Mã Đằng',
  'Công Tôn Toản',
  'Lưu Biểu',
  'Tôn Thượng Hương',
};

/// Danh sách từ điển tên Chiến pháp chuẩn (tiếng Việt) phục vụ đối chiếu OCR & gợi ý mapping.
/// Bao phủ trọn vẹn 48 Chiến pháp Cam + 29 Chiến pháp Tím S1 chuẩn bản VN.
final Set<String> kKnownTacticDictionary = {
  ...kVerifiedSimTactics,
  ...kEstimatedEnemyTactics,
  // 31 Chiến pháp S1 địch đã xác nhận 100% Đồ Giám VN (28/12/2026)
  'Bách Chiến Bất Bại',
  'Bóc Lột Tàn Nhẫn',
  'Liệu Sự Như Thần',
  'Lập Kế',
  'Sét Đánh Trên Đầu',
  'Đánh Bất Ngờ',
  'Kỳ Môn Độn Giáp',
  'Đột Kích Ngàn Dặm',
  'Lửa Rực Đốt Doanh',
  'Thiết Kỵ Càn Quét',
  'Bát Chiến',
  'Không Thể Ngăn Chặn',
  'Dồn Sức Chờ',
  'Phục Binh Tứ Bề',
  'Nhìn Người Chọn Thế',
  'Vững Như Bàn Thạch',
  'Chặn Đường Lương Địch',
  'Vạch Đường Chỉ Lối',
  'Quan Sát Tinh Tường',
  'Văn Võ Song Toàn',
  'Dũng Cảm Vô Song',
  'Thừa Cơ Xâm Nhập',
  'Mưu Đánh Kho Lương',
  'Tập Kích Bất Ngờ',
  'Gió Cuốn Mây Tàn',
  'Xả Thân Vì Nghĩa',
  'Mượn Lực Thiên Tai',
  'Lấy Tĩnh Chế Động',
  'Phá Đội Hình Địch',
};

enum NameMatchStatus {
  exact,
  diacriticFixed,
  prefixFixed,
  fuzzyFixed,
  unmatched,
}

class NameMatchResult {
  final String raw;
  final String matched;
  final NameMatchStatus status;

  const NameMatchResult({
    required this.raw,
    required this.matched,
    required this.status,
  });

  bool get wasAutoFixed =>
      status == NameMatchStatus.diacriticFixed ||
      status == NameMatchStatus.prefixFixed ||
      status == NameMatchStatus.fuzzyFixed;

  bool get isMatched => status != NameMatchStatus.unmatched;
}

String _cleanSpaces(String input) =>
    input.replaceAll(RegExp(r'\s+'), ' ').trim();

int _levenshtein(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;

  var prev = List<int>.generate(b.length + 1, (i) => i);
  var curr = List<int>.filled(b.length + 1, 0);

  for (var i = 1; i <= a.length; i++) {
    curr[0] = i;
    final ca = a.codeUnitAt(i - 1);
    for (var j = 1; j <= b.length; j++) {
      final cost = ca == b.codeUnitAt(j - 1) ? 0 : 1;
      final del = prev[j] + 1;
      final ins = curr[j - 1] + 1;
      final sub = prev[j - 1] + cost;
      curr[j] = del < ins ? (del < sub ? del : sub) : (ins < sub ? ins : sub);
    }
    final tmp = prev;
    prev = curr;
    curr = tmp;
  }
  return prev[b.length];
}

double _similarity(String normA, String normB) {
  if (normA.isEmpty || normB.isEmpty) return 0;
  final maxLen = normA.length > normB.length ? normA.length : normB.length;
  final dist = _levenshtein(normA, normB);
  final charSim = 1.0 - (dist / maxLen);

  final wordsA = normA.split(' ').where((w) => w.isNotEmpty).toSet();
  final wordsB = normB.split(' ').where((w) => w.isNotEmpty).toSet();
  if (wordsA.isEmpty || wordsB.isEmpty) return charSim;
  final inter = wordsA.intersection(wordsB).length;
  final union = wordsA.union(wordsB).length;
  final jaccard = inter / union;

  return charSim * 0.65 + jaccard * 0.35;
}

/// Khớp tên đọc từ OCR (có thể sai dấu, thiếu dòng thứ 2 do xuống dòng, hoặc lỗi ký tự nhỏ)
/// về tên tiếng Việt chuẩn trong [dictionary].
NameMatchResult matchKnownName(String rawInput, Iterable<String> dictionary) {
  final cleaned = _cleanSpaces(rawInput);
  if (cleaned.isEmpty) {
    return const NameMatchResult(
      raw: '',
      matched: '',
      status: NameMatchStatus.unmatched,
    );
  }

  final normRaw = removeVietnameseDiacritics(cleaned);
  final entries = dictionary.toSet().toList(growable: false);

  // 1. Exact case-insensitive match
  for (final cand in entries) {
    if (cand.toLowerCase() == cleaned.toLowerCase()) {
      return NameMatchResult(
        raw: cleaned,
        matched: cand,
        status: NameMatchStatus.exact,
      );
    }
  }

  // 2. Exact accent-insensitive match (fixes wrong Vietnamese diacritics)
  for (final cand in entries) {
    if (removeVietnameseDiacritics(cand) == normRaw) {
      return NameMatchResult(
        raw: cleaned,
        matched: cand,
        status: NameMatchStatus.diacriticFixed,
      );
    }
  }

  // 3. Prefix match (handles wrapped 2-line tactic names where OCR only read line 1)
  final rawWords = normRaw.split(' ').where((w) => w.isNotEmpty).toList();
  if (rawWords.length >= 2 && normRaw.length >= 5) {
    String? bestPrefix;
    var bestExtraLen = 1 << 30;
    for (final cand in entries) {
      final normCand = removeVietnameseDiacritics(cand);
      if (normCand.startsWith('$normRaw ')) {
        final extra = normCand.length - normRaw.length;
        if (extra < bestExtraLen) {
          bestExtraLen = extra;
          bestPrefix = cand;
        }
      }
    }
    if (bestPrefix != null) {
      return NameMatchResult(
        raw: cleaned,
        matched: bestPrefix,
        status: NameMatchStatus.prefixFixed,
      );
    }
  }

  // 4. Fuzzy match (minor OCR character typos)
  String? bestFuzzy;
  var bestScore = 0.0;
  for (final cand in entries) {
    final normCand = removeVietnameseDiacritics(cand);
    final score = _similarity(normRaw, normCand);
    if (score > bestScore) {
      bestScore = score;
      bestFuzzy = cand;
    }
  }
  if (bestFuzzy != null && bestScore >= 0.72) {
    return NameMatchResult(
      raw: cleaned,
      matched: bestFuzzy,
      status: NameMatchStatus.fuzzyFixed,
    );
  }

  return NameMatchResult(
    raw: cleaned,
    matched: cleaned,
    status: NameMatchStatus.unmatched,
  );
}
