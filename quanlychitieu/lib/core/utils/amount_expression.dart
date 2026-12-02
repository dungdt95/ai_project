/// Tính biểu thức số tiền người dùng gõ, ví dụ `50k+20k`, `1,5tr`, `2.000.000 ÷ 4`.
///
/// Quy ước: `.` là dấu ngăn cách nghìn, `,` là dấu thập phân, hậu tố `k` = ×1.000,
/// `tr` = ×1.000.000. Phép `× ÷` (hoặc `* /`) được ưu tiên hơn `+ −`.
/// Trả về `null` khi biểu thức sai, chia cho 0 hoặc kết quả ≤ 0.
double? evaluateAmountExpression(String input) {
  final text = input.toLowerCase().replaceAll('−', '-').replaceAll(RegExp(r'\s+'), '');
  if (text.isEmpty) return null;

  final tokens = <Object>[]; // double hoặc String toán tử
  final numberRe = RegExp(r'(\d[\d.]*(?:,\d+)?|,\d+)(tr|k)?');
  var i = 0;
  while (i < text.length) {
    final ch = text[i];
    if ('+-×÷*/'.contains(ch)) {
      if (tokens.isEmpty || tokens.last is String) return null;
      tokens.add(switch (ch) { '*' => '×', '/' => '÷', _ => ch });
      i++;
      continue;
    }
    final m = numberRe.matchAsPrefix(text, i);
    if (m == null) return null;
    final value = double.tryParse(m[1]!.replaceAll('.', '').replaceAll(',', '.'));
    if (value == null) return null;
    final multiplier = switch (m[2]) { 'k' => 1e3, 'tr' => 1e6, _ => 1.0 };
    tokens.add(value * multiplier);
    i = m.end;
  }
  if (tokens.isEmpty || tokens.last is String) return null;

  // Lượt 1: nhân/chia; lượt 2: cộng/trừ.
  final terms = <Object>[tokens.first];
  for (var k = 1; k < tokens.length; k += 2) {
    final op = tokens[k] as String;
    final rhs = tokens[k + 1] as double;
    if (op == '×' || op == '÷') {
      final lhs = terms.removeLast() as double;
      if (op == '÷' && rhs == 0) return null;
      terms.add(op == '×' ? lhs * rhs : lhs / rhs);
    } else {
      terms
        ..add(op)
        ..add(rhs);
    }
  }
  var result = terms.first as double;
  for (var k = 1; k < terms.length; k += 2) {
    final rhs = terms[k + 1] as double;
    result = terms[k] == '+' ? result + rhs : result - rhs;
  }
  if (!result.isFinite || result <= 0) return null;
  return result;
}
