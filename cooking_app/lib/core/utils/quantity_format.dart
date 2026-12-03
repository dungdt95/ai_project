const _countableUnits = {
  'quả',
  'củ',
  'tép',
  'trái',
  'cây',
  'lát',
  'miếng',
  'bó',
  'nhánh',
  'con',
  'chén',
  'bát',
  'ổ',
  'cái',
};
const _spoonUnits = {
  'thìa',
  'muỗng',
  'thìa canh',
  'thìa cà phê',
  'muỗng canh',
  'muỗng cà phê',
};
const _metricSmall = {'g', 'ml'};
const _metricLarge = {'kg', 'l'};

double _roundTo(double value, double step) => (value / step).round() * step;

/// Nhân định lượng theo số người và làm tròn theo loại đơn vị (PLAN §3.3).
/// `quantity == null` ("vừa đủ") được giữ nguyên, không nhân.
double? scaleQuantity({
  required double? quantity,
  required String unit,
  required int servings,
  required int baseServings,
}) {
  if (quantity == null) return null;
  if (baseServings <= 0 || servings == baseServings) return quantity;
  final scaled = quantity * servings / baseServings;
  final u = unit.trim().toLowerCase();
  if (_countableUnits.contains(u)) {
    final rounded = _roundTo(scaled, 0.5);
    return rounded < 0.5 ? 0.5 : rounded;
  }
  if (_metricSmall.contains(u)) {
    if (scaled < 20) return _roundTo(scaled, 1).clamp(1, double.infinity);
    if (scaled < 100) return _roundTo(scaled, 5);
    return _roundTo(scaled, 10);
  }
  if (_metricLarge.contains(u)) {
    return (scaled * 100).round() / 100;
  }
  if (_spoonUnits.contains(u)) {
    final rounded = _roundTo(scaled, 0.25);
    return rounded < 0.25 ? 0.25 : rounded;
  }
  return (scaled * 10).round() / 10;
}

String _plain(double value, int maxDecimals) {
  var s = value.toStringAsFixed(maxDecimals);
  if (s.contains('.')) {
    s = s.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  }
  return s.replaceAll('.', ',');
}

String _fractionText(double value) {
  final whole = value.floor();
  final frac = value - whole;
  String? symbol;
  if ((frac - 0.25).abs() < 0.01) symbol = '¼';
  if ((frac - 0.5).abs() < 0.01) symbol = '½';
  if ((frac - 0.75).abs() < 0.01) symbol = '¾';
  if (symbol == null) {
    return (frac < 0.01) ? '$whole' : _plain(value, 2);
  }
  return whole == 0 ? symbol : '$whole$symbol';
}

/// Chuỗi hiển thị định lượng: "250 g", "1½ thìa", "vừa đủ" (dấu thập phân là dấu phẩy).
String formatQuantity(double? quantity, String unit) {
  final u = unit.trim();
  if (quantity == null) return u;
  final lower = u.toLowerCase();
  final number = _spoonUnits.contains(lower)
      ? _fractionText(quantity)
      : _plain(quantity, 2);
  return u.isEmpty ? number : '$number $u';
}
