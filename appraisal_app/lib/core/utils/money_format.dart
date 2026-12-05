import 'package:intl/intl.dart';

/// Tiền tệ app hỗ trợ (cài đặt VND/USD, PLAN §5). Đầu tiên là mặc định.
const List<String> supportedCurrencies = ['VND', 'USD'];
const String defaultCurrency = 'VND';

/// Chuẩn hoá mã tiền tệ; "VNĐ"/"vnd"/"đ"/"₫"/"đồng" → VND, "$"/"usd" → USD; lạ/rỗng → mặc định.
String normalizeCurrency(String? code) {
  final c = code?.trim().toLowerCase() ?? '';
  if (const ['vnd', 'vnđ', 'đ', '₫', 'đồng'].contains(c)) return 'VND';
  if (const ['usd', r'$'].contains(c)) return 'USD';
  return defaultCurrency;
}

/// Như [normalizeCurrency] nhưng giữ mã lạ (viết hoa) như "EUR" thay vì đổi thành VND.
String canonicalCurrency(String? code) {
  final c = code?.trim() ?? '';
  if (c.isEmpty) return defaultCurrency;
  final n = normalizeCurrency(c);
  final lower = c.toLowerCase();
  const known = ['vnd', 'vnđ', 'đ', '₫', 'đồng', 'usd', r'$'];
  return known.contains(lower) ? n : c.toUpperCase();
}

const Map<String, double> _unitSuffixes = {
  'k': 1e3,
  'nghìn': 1e3,
  'ngàn': 1e3,
  'tr': 1e6,
  'triệu': 1e6,
  'tỷ': 1e9,
  'tỉ': 1e9,
};

/// Đọc số khoan dung: số thật hoặc chuỗi có ký hiệu tiền, khoảng trắng, dấu ngăn
/// nghìn ("1.200.000", "1,200,000", "12,5", "$1,200.50") và hậu tố đơn vị không phân
/// biệt hoa thường: k/nghìn/ngàn ×10³, tr/triệu ×10⁶, tỷ/tỉ ×10⁹ ("1,2 triệu", "1.5tr",
/// "150k"). Trước hậu tố, một dấu phân cách đơn là dấu thập phân. Hậu tố lạ, âm, 0,
/// không phải số → null.
double? parseLooseNumber(Object? value) {
  if (value is num) {
    if (value.isNaN || value.isInfinite || value <= 0) return null;
    return value.toDouble();
  }
  if (value is! String) return null;
  var text = value.toLowerCase();
  for (final token in const ['đồng', 'vnđ', 'vnd', 'usd', '₫', r'$', 'đ']) {
    text = text.replaceAll(token, ' ');
  }
  final m = RegExp(r'^([\d.,\s\-]*?)\s*([^\d.,\s\-]*)$')
      .firstMatch(text.trim());
  if (m == null) return null;
  final unit = m.group(2) ?? '';
  var multiplier = 1.0;
  if (unit.isNotEmpty) {
    final found = _unitSuffixes[unit];
    if (found == null) return null;
    multiplier = found;
  }
  final s = (m.group(1) ?? '').replaceAll(RegExp(r'\s'), '');
  if (s.isEmpty || s.contains('-')) return null;
  final lastDot = s.lastIndexOf('.');
  final lastComma = s.lastIndexOf(',');
  final dots = '.'.allMatches(s).length;
  final commas = ','.allMatches(s).length;
  String normalized;
  if (lastDot >= 0 && lastComma >= 0) {
    // Có cả hai: dấu đứng sau cùng là phần thập phân.
    final decimalSep = lastDot > lastComma ? '.' : ',';
    final groupSep = decimalSep == '.' ? ',' : '.';
    normalized = s.replaceAll(groupSep, '').replaceAll(decimalSep, '.');
  } else if (lastDot >= 0 || lastComma >= 0) {
    final sep = lastDot >= 0 ? '.' : ',';
    final count = lastDot >= 0 ? dots : commas;
    final tail = s.length - s.lastIndexOf(sep) - 1;
    // Lặp lại hoặc đúng 3 chữ số phía sau → ngăn nghìn (trừ khi có hậu tố đơn vị);
    // còn lại là thập phân.
    final isGrouping =
        count > 1 || (unit.isEmpty && tail == 3 && s.indexOf(sep) > 0);
    normalized = isGrouping ? s.replaceAll(sep, '') : s.replaceAll(sep, '.');
  } else {
    normalized = s;
  }
  final n = double.tryParse(normalized);
  if (n == null || n.isNaN || n.isInfinite || n <= 0) return null;
  // Làm tròn để 1.2 × 10⁶ ra đúng 1200000, không dính sai số nhị phân.
  return double.parse((n * multiplier).toStringAsFixed(4));
}

/// Định dạng tiền: "1.200.000 ₫" (VND) / "$1,200" (USD); mã khác → "1,200 EUR".
String formatMoney(num amount, String currency) {
  final code = currency.trim().toUpperCase();
  if (code == 'VND') {
    return NumberFormat.currency(
      locale: 'vi_VN',
      symbol: '₫',
      decimalDigits: 0,
    ).format(amount);
  }
  if (code == 'USD') {
    return NumberFormat.currency(
      locale: 'en_US',
      symbol: r'$',
      decimalDigits: amount == amount.roundToDouble() ? 0 : 2,
    ).format(amount);
  }
  final label = code.isEmpty ? defaultCurrency : code;
  return '${NumberFormat.decimalPattern('en_US').format(amount)} $label';
}
