import 'text_normalizer.dart';

/// Số tiền tìm thấy trong câu, kèm vị trí trên chuỗi đã chuẩn hóa ([foldVietnamese]).
class AmountMatch {
  final double value;
  final int start;
  final int end;
  const AmountMatch(this.value, this.start, this.end);

  @override
  String toString() => 'AmountMatch($value, $start-$end)';
}

/// Tìm số tiền đầu tiên trong [folded] (đã qua [foldVietnamese]).
///
/// Hỗ trợ `50k`, `50 nghìn`, `1tr5`, `1,5tr`, `2 triệu`, `1 củ`, `250.000đ`, `250000`,
/// `năm mươi nghìn`, `một triệu rưỡi`... Số ngày/giờ/ngày tháng (`ngày 15`, `15/11`, `8h`)
/// không bị coi là tiền. Số trần < 1.000 không được đoán thành tiền.
AmountMatch? extractAmount(String folded) {
  final text = _maskNonMoney(folded);
  final candidates = <AmountMatch>[
    ..._unitMatches(text),
    ..._wordMatches(text),
  ]..sort((a, b) => a.start.compareTo(b.start));
  if (candidates.isNotEmpty) return candidates.first;
  return _bareMatch(text);
}

// Số kiểu nhóm nghìn (250.000, 1,500,000) hoặc thập phân (1,5 / 2.5).
const _num = r'(\d{1,3}(?:[.,]\d{3})+|\d+(?:[.,]\d+)?)';

final _nonMoney = <RegExp>[
  RegExp(r'\d{1,2}/\d{1,2}(?:/\d{2,4})?'),
  RegExp(r'\b(?:ngay|thang|tuan|nam|luc|lan)\s*\d+'),
  // "thu 2" là thứ trong tuần; "thu 5tr" là khoản thu nên không che.
  RegExp(r'\bthu\s*[2-7](?![\d.,]|\s*(?:k|tr|trieu|nghin|ngan|cu|ty)(?![a-z]))'),
  RegExp(
      r'\d+\s*(?:h|gio|phut|ngay|thang|nam|tuoi|nguoi|kg|km|ly|cai|phan|chen|tuan|lan|tiet)(?![a-z])'),
];

String _maskNonMoney(String text) {
  final spans = <(int, int)>[];
  for (final re in _nonMoney) {
    for (final m in re.allMatches(text)) {
      spans.add((m.start, m.end));
    }
  }
  return blankSpans(text, spans);
}

double _parseNumber(String token) {
  final grouped = RegExp(r'^\d{1,3}(?:[.,]\d{3})+$').hasMatch(token);
  final cleaned = grouped ? token.replaceAll(RegExp(r'[.,]'), '') : token.replaceAll(',', '.');
  return double.parse(cleaned);
}

double _unitFactor(String unit) => switch (unit) {
      'k' || 'nghin' || 'ngan' => 1e3,
      'trieu' || 'tr' || 'cu' => 1e6,
      _ => 1e9, // ty, ti
    };

// 1tr5 / 1tr250 (số dính liền = phần thập phân), "1 triệu rưỡi", "2 triệu 500 nghìn".
final _millionRe = RegExp(
    (r'(?<![\d.,])NUM\s*(trieu|tr|cu|ty|ti)(?![a-z])'
            r'(?:(\d{1,3})(?!\d)|\s*ruoi(?![a-z])|\s*(\d+)\s*(k|nghin|ngan)(?![a-z]))?')
        .replaceFirst('NUM', _num));
final _thousandRe = RegExp(
    r'(?<![\d.,])NUM\s*(k|nghin|ngan)(?![a-z])(\s*ruoi(?![a-z]))?'.replaceFirst('NUM', _num));

Iterable<AmountMatch> _unitMatches(String text) sync* {
  for (final m in _millionRe.allMatches(text)) {
    final factor = _unitFactor(m[2]!);
    var value = _parseNumber(m[1]!) * factor;
    if (m[3] != null) {
      value += double.parse('0.${m[3]}') * factor;
    } else if (m[0]!.contains('ruoi')) {
      value += factor / 2;
    } else if (m[4] != null) {
      value += double.parse(m[4]!) * _unitFactor(m[5]!);
    }
    yield AmountMatch(value, m.start, m.end);
  }
  for (final m in _thousandRe.allMatches(text)) {
    var value = _parseNumber(m[1]!) * 1e3;
    if (m[3] != null) value += 500;
    yield AmountMatch(value, m.start, m.end);
  }
}

// Số trần ≥ 1.000, có thể kèm đ/vnd/dong.
final _bareRe =
    RegExp(r'(?<![\d.,])(\d{1,3}(?:[.,]\d{3})+|\d+)\s*(?:d|vnd|dong)?(?![a-z0-9])');

AmountMatch? _bareMatch(String text) {
  for (final m in _bareRe.allMatches(text)) {
    final v = _parseNumber(m[1]!);
    if (v >= 1000) return AmountMatch(v, m.start, m.end);
  }
  return null;
}

// ── Số bằng chữ ──────────────────────────────────────────────────────────────

const _digitWords = <String, int>{
  'khong': 0, 'mot': 1, 'hai': 2, 'ba': 3, 'bon': 4, 'tu': 4,
  'nam': 5, 'lam': 5, 'sau': 6, 'bay': 7, 'tam': 8, 'chin': 9,
};
const _tensWords = {'muoi', 'chuc'};
const _fillerWords = {'linh', 'le'};
const _thousandWords = {'nghin', 'ngan', 'k'};
const _millionWords = {'trieu', 'tr', 'cu'};
const _billionWords = {'ty', 'ti'};

bool _isNumberWord(String w) =>
    _digitWords.containsKey(w) ||
    _tensWords.contains(w) ||
    _fillerWords.contains(w) ||
    w == 'tram' ||
    w == 'ruoi' ||
    _thousandWords.contains(w) ||
    _millionWords.contains(w) ||
    _billionWords.contains(w);

Iterable<AmountMatch> _wordMatches(String text) sync* {
  final tokens = RegExp(r'[a-z]+').allMatches(text).toList();
  var i = 0;
  while (i < tokens.length) {
    if (!_isNumberWord(tokens[i][0]!)) {
      i++;
      continue;
    }
    var j = i;
    while (j < tokens.length &&
        _isNumberWord(tokens[j][0]!) &&
        // Các từ chỉ cách nhau bởi khoảng trắng.
        (j == i || text.substring(tokens[j - 1].end, tokens[j].start).trim().isEmpty)) {
      j++;
    }
    final words = [for (var k = i; k < j; k++) tokens[k][0]!];
    final value = _evalWords(words);
    if (value != null) yield AmountMatch(value, tokens[i].start, tokens[j - 1].end);
    i = j;
  }
}

/// Tính giá trị dãy từ chỉ số. Phải có từ chỉ hàng (mươi/chục/trăm/nghìn/triệu/tỷ) đi kèm,
/// nếu không "năm", "tư"... trong câu thường bị bắt nhầm.
double? _evalWords(List<String> words) {
  var total = 0.0;
  var group = 0.0; // phần < 1000 đang gom
  int? pending; // chữ số chờ hàng
  var hasUnit = false;
  var hasDigit = false;
  var sawBigUnit = false;
  double? lastBig;

  double closeGroup() {
    final g = group + (pending ?? 0);
    pending = null;
    group = 0;
    return g;
  }

  for (final w in words) {
    if (_fillerWords.contains(w)) continue;
    if (_digitWords.containsKey(w)) {
      if (pending != null) return null; // hai chữ số liền nhau: không phải số tiền
      pending = _digitWords[w];
      hasDigit = true;
    } else if (_tensWords.contains(w)) {
      group += (pending ?? 1) * 10;
      pending = null;
      hasUnit = true;
    } else if (w == 'tram') {
      if (pending == null && !hasDigit) return null;
      group += (pending ?? 1) * 100;
      pending = null;
      hasUnit = true;
    } else if (w == 'ruoi') {
      if (lastBig == null) return null;
      total += lastBig / 2;
      lastBig = null;
    } else {
      final factor = _thousandWords.contains(w)
          ? 1e3
          : _millionWords.contains(w)
              ? 1e6
              : 1e9;
      final g = closeGroup();
      if (g == 0 && !hasDigit) return null;
      total += (g == 0 ? 1 : g) * factor;
      lastBig = factor;
      hasUnit = true;
      sawBigUnit = true;
    }
  }
  total += closeGroup();
  if (!hasUnit || total <= 0) return null;
  // "hai trăm", "năm chục" không nói nghìn → hiểu là nghìn đồng.
  if (!sawBigUnit && total < 1000) total *= 1000;
  return total;
}
