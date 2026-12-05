import 'dart:convert';

import '../core/utils/money_format.dart';
import 'json_reader.dart';

/// Nguồn tham khảo lấy từ `groundingMetadata` của Gemini.
class PriceSource {
  const PriceSource({required this.uri, required this.title});

  final String uri;
  final String title;

  Map<String, Object?> toJson() => {'uri': uri, 'title': title};
}

/// Lý do không ước giá (PLAN §4.7).
enum PriceSkipReason {
  likelyFake('Món đồ có vẻ là hàng giả'),
  lowConfidence('Nhận dạng chưa đủ chắc chắn');

  const PriceSkipReason(this.label);
  final String label;

  static PriceSkipReason? parse(Object? v) {
    for (final r in values) {
      if (r.name == v) return r;
    }
    return null;
  }
}

/// Kết quả ước giá lưu ở `checks.price_json`: khoảng giá hoặc "chưa đủ cơ sở".
class PriceEstimate {
  const PriceEstimate({
    required this.currency,
    required this.low,
    required this.high,
    this.basis = '',
    this.grounded = false,
    this.sources = const [],
  }) : skipReason = null;

  const PriceEstimate.insufficient(PriceSkipReason this.skipReason)
    : currency = defaultCurrency,
      low = 0,
      high = 0,
      basis = '',
      grounded = false,
      sources = const [];

  /// Đọc từ `price_json`; dữ liệu sai → [DataFormatException] tiếng Việt.
  factory PriceEstimate.fromJson(Object? raw) {
    final r = JsonReader.of(raw, 'ước giá');
    final skip = PriceSkipReason.parse(r.json['skipReason']);
    if (skip != null) return PriceEstimate.insufficient(skip);
    final low = parseLooseNumber(r.json['low']);
    final high = parseLooseNumber(r.json['high']);
    if (low == null || high == null) {
      throw const DataFormatException('Kết quả ước giá đã lưu không hợp lệ.');
    }
    final sources = <PriceSource>[];
    final list = r.json['sources'];
    if (list is List) {
      for (final e in list) {
        final uri = e is Map && e['uri'] is String
            ? (e['uri'] as String).trim()
            : null;
        final parsed = uri == null ? null : Uri.tryParse(uri);
        // Dữ liệu đã lưu cũng phải là liên kết http/https có host (không mở scheme lạ).
        if (e is Map &&
            uri != null &&
            parsed != null &&
            (parsed.scheme == 'https' || parsed.scheme == 'http') &&
            parsed.host.isNotEmpty) {
          sources.add(
            PriceSource(
              uri: uri,
              title: e['title'] is String ? e['title'] as String : '',
            ),
          );
        }
      }
    }
    return PriceEstimate(
      currency: canonicalCurrency(r.optString('currency')),
      low: low,
      high: high,
      basis: r.optString('basis') ?? '',
      grounded: r.json['grounded'] == true,
      sources: sources,
    );
  }

  final String currency;
  final double low;
  final double high;
  final String basis;

  /// false = AI ước lượng không có nguồn tham khảo (không có/không dùng được google_search).
  final bool grounded;
  final List<PriceSource> sources;

  /// Khác null = không ước giá.
  final PriceSkipReason? skipReason;

  bool get isInsufficient => skipReason != null;

  PriceEstimate copyWith({bool? grounded, List<PriceSource>? sources}) =>
      PriceEstimate(
        currency: currency,
        low: low,
        high: high,
        basis: basis,
        grounded: grounded ?? this.grounded,
        sources: sources ?? this.sources,
      );

  Map<String, Object?> toJson() => isInsufficient
      ? {'skipReason': skipReason?.name}
      : {
          'currency': currency,
          'low': low,
          'high': high,
          'basis': basis,
          'grounded': grounded,
          'sources': [for (final s in sources) s.toJson()],
        };
}

/// Lỗi AI trả giá không đọc được; là [FormatException] để service thử lại 1 lần.
class PriceParseException extends FormatException {
  const PriceParseException(super.message);
}

/// Khối `{…}` đầu tiên (cân ngoặc, bỏ qua ngoặc trong chuỗi) hoặc null.
String? _firstJsonObject(String text) {
  final start = text.indexOf('{');
  if (start < 0) return null;
  var depth = 0;
  var inString = false;
  var escaped = false;
  for (var i = start; i < text.length; i++) {
    final c = text[i];
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (c == r'\') {
        escaped = true;
      } else if (c == '"') {
        inString = false;
      }
      continue;
    }
    if (c == '"') {
      inString = true;
    } else if (c == '{') {
      depth++;
    } else if (c == '}') {
      depth--;
      if (depth == 0) return text.substring(start, i + 1);
    }
  }
  return null;
}

/// Parser khoan dung cho text của model (PLAN §4.7): lấy khối `{…}` đầu tiên (kể cả
/// trong rào ```json hay lẫn chữ), `low > high` → đảo, số âm / không phải số → bỏ.
/// Cả hai cận đều hỏng → [PriceParseException]; chỉ còn một cận → coi là giá cố định.
/// [fallbackCurrency] dùng khi AI không ghi tiền tệ.
PriceEstimate parsePriceEstimate(
  String text, {
  String fallbackCurrency = defaultCurrency,
}) {
  final block = _firstJsonObject(text);
  if (block == null) {
    throw const PriceParseException('AI không trả khoảng giá.');
  }
  final Object? json;
  try {
    json = jsonDecode(block);
  } on FormatException {
    throw const PriceParseException('AI trả khoảng giá sai định dạng.');
  }
  if (json is! Map) {
    throw const PriceParseException('AI trả khoảng giá sai định dạng.');
  }
  var low = parseLooseNumber(json['low']);
  var high = parseLooseNumber(json['high']);
  if (low == null && high == null) {
    throw const PriceParseException('AI không trả khoảng giá hợp lệ.');
  }
  low ??= high;
  high ??= low;
  if (low != null && high != null && low > high) {
    final t = low;
    low = high;
    high = t;
  }
  final rawCurrency = json['currency'];
  final currency = rawCurrency is String
      ? rawCurrency.trim().toUpperCase()
      : '';
  final basis = json['basis'];
  return PriceEstimate(
    currency: currency.isEmpty
        ? normalizeCurrency(fallbackCurrency)
        : canonicalCurrency(currency),
    low: low ?? 0,
    high: high ?? 0,
    basis: basis is String ? basis.trim() : '',
  );
}
