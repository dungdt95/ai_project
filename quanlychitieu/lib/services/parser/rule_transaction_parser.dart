import '../../data/models/category.dart';
import 'amount_extractor.dart';
import 'category_matcher.dart';
import 'date_extractor.dart';
import 'text_normalizer.dart';

/// Kết quả phân tích một câu nhập nhanh.
class ParsedTransaction {
  /// null = không tìm thấy số tiền.
  final double? amount;
  final String type; // 'expense' | 'income'
  final int? categoryId;
  final String? categoryName;
  final DateTime date;
  final String note;

  /// 0..1. Thấp (< 0.6) khi thiếu số tiền hoặc không khớp danh mục.
  final double confidence;

  const ParsedTransaction({
    required this.amount,
    required this.type,
    required this.categoryId,
    required this.categoryName,
    required this.date,
    required this.note,
    required this.confidence,
  });

  bool get hasAmount => amount != null;

  @override
  String toString() =>
      'ParsedTransaction($amount, $type, cat=$categoryName, $date, "$note", $confidence)';
}

/// Danh mục dự phòng khi không khớp: "Khác" của [type], nếu không có thì danh mục đầu tiên.
Category? fallbackCategory(String type, List<Category> categories) {
  final ofType = categories.where((c) => c.type == type).toList();
  for (final c in ofType) {
    if (foldVietnamese(c.name) == 'khac') return c;
  }
  return ofType.isEmpty ? null : ofType.first;
}

/// Phân tích câu tiếng Việt tự nhiên thành giao dịch, hoàn toàn offline. Thuần Dart;
/// [now] được truyền vào để test được.
ParsedTransaction parseTransaction(
  String text,
  List<Category> categories, {
  required DateTime now,
}) {
  final original = text.trim();
  final folded = foldVietnamese(original);
  // Chuẩn hóa đổi độ dài (chuỗi tổ hợp NFD) thì vị trí không còn dùng được để cắt ghi chú.
  final alignable = folded.length == original.length;

  final amountMatch = extractAmount(folded);
  final withoutAmount = amountMatch == null
      ? folded
      : blankSpans(folded, [(amountMatch.start, amountMatch.end)]);
  final dateMatch = extractDate(withoutAmount, now);
  final today = DateTime(now.year, now.month, now.day);
  final date = dateMatch?.date ?? today;

  // Loại: khớp danh mục (cả hai loại) rồi đối chiếu với dấu hiệu "khoản thu".
  final cue = hasIncomeCue(folded, original: original);
  var match = matchCategory(folded, categories, original: original);
  if (cue && match != null && match.category.type != 'income') {
    match = matchCategory(folded, categories, type: 'income', original: original);
  }
  final type = match?.category.type ?? (cue ? 'income' : 'expense');

  var confidence = 0.0;
  if (amountMatch != null) confidence += 0.5;
  if (match != null) confidence += amountMatch != null ? 0.4 : 0.3;
  if (dateMatch != null && amountMatch != null) confidence += 0.1;

  final spans = <(int, int)>[
    if (amountMatch != null) (amountMatch.start, amountMatch.end),
    if (dateMatch != null) (dateMatch.start, dateMatch.end),
  ];
  final note = alignable ? _cleanNote(blankSpans(original, spans)) : original;

  return ParsedTransaction(
    amount: amountMatch?.value,
    type: type,
    categoryId: match?.category.id,
    categoryName: match?.category.name,
    date: date,
    note: note,
    confidence: confidence.clamp(0.0, 1.0),
  );
}

String _cleanNote(String s) => s
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll(RegExp(r'^[\s,.;:\-–]+|[\s,.;:\-–]+$'), '')
    .trim();
