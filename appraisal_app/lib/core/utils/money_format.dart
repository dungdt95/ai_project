import 'package:intl/intl.dart';

/// Tiền tệ app hỗ trợ (cài đặt VND/USD, PLAN §5). Đầu tiên là mặc định.
const List<String> supportedCurrencies = ['VND', 'USD'];
const String defaultCurrency = 'VND';

/// Chuẩn hoá mã tiền tệ; lạ/rỗng → [defaultCurrency].
String normalizeCurrency(String? code) {
  final c = code?.trim().toUpperCase() ?? '';
  return supportedCurrencies.contains(c) ? c : defaultCurrency;
}

/// Đọc số khoan dung: số thật hoặc chuỗi có ký hiệu tiền, khoảng trắng, dấu ngăn
/// nghìn ("1.200.000", "1,200,000", "12,5", "$1,200.50"). Âm, 0, không phải số → null.
double? parseLooseNumber(Object? value) {
  if (value is num) {
    if (value.isNaN || value.isInfinite || value <= 0) return null;
    return value.toDouble();
  }
  if (value is! String) return null;
  final s = value.replaceAll(RegExp(r'[^\d.,\-]'), '');
  if (s.isEmpty || s.startsWith('-') || s.contains('-')) return null;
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
    // Lặp lại hoặc đúng 3 chữ số phía sau → ngăn nghìn; còn lại là thập phân.
    final isGrouping = count > 1 || (tail == 3 && s.indexOf(sep) > 0);
    normalized = isGrouping ? s.replaceAll(sep, '') : s.replaceAll(sep, '.');
  } else {
    normalized = s;
  }
  final n = double.tryParse(normalized);
  if (n == null || n.isNaN || n.isInfinite || n <= 0) return null;
  return n;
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
