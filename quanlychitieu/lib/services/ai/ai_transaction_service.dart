import 'dart:typed_data';
import '../../core/utils/formatters.dart';
import '../../data/models/category.dart';
import '../parser/rule_transaction_parser.dart';
import '../parser/text_normalizer.dart';
import 'ai_client.dart';

const _badJson = AiException(AiErrorCode.badResponse, 'AI trả về kết quả không hợp lệ. Hãy thử lại.');

const Map<String, dynamic> kParseSchema = {
  'type': 'OBJECT',
  'properties': {
    'amount': {'type': 'NUMBER', 'description': 'Số tiền bằng đồng (VND), số dương'},
    'type': {'type': 'STRING', 'enum': ['expense', 'income']},
    'category_name': {'type': 'STRING', 'description': 'Một tên trong danh sách danh mục'},
    'date': {'type': 'STRING', 'description': 'yyyy-MM-dd'},
    'note': {'type': 'STRING'},
  },
  'required': ['amount', 'type', 'category_name', 'date'],
};

const Map<String, dynamic> kReceiptSchema = {
  'type': 'OBJECT',
  'properties': {
    'total': {'type': 'NUMBER', 'description': 'Tổng tiền thanh toán bằng đồng (VND)'},
    'date': {'type': 'STRING', 'description': 'yyyy-MM-dd, bỏ trống nếu không thấy'},
    'category_name': {'type': 'STRING', 'description': 'Một tên trong danh sách danh mục'},
    'items': {
      'type': 'ARRAY',
      'items': {'type': 'STRING'},
      'description': 'Tên các món, ngắn gọn',
    },
  },
  'required': ['total'],
};

/// Kết quả đọc hóa đơn, dùng để điền sẵn form thêm giao dịch.
class ReceiptData {
  final double total;
  final DateTime date;
  final int? categoryId;
  final String note;
  const ReceiptData({
    required this.total,
    required this.date,
    required this.categoryId,
    required this.note,
  });
}

double? _positiveAmount(Object? v) {
  final n = v is num ? v.toDouble() : (v is String ? double.tryParse(v.trim()) : null);
  if (n == null || !n.isFinite || n <= 0) return null;
  return n;
}

/// Ngày hợp lệ và không quá hôm nay + 1; ngược lại dùng hôm nay.
DateTime _validDate(Object? v, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  if (v is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v.trim())) return today;
  final d = DateTime.tryParse(v.trim());
  if (d == null || toIso(d) != v.trim()) return today; // loại 2026-02-31 bị DateTime tự dồn ngày
  if (d.isAfter(DateTime(today.year, today.month, today.day + 1))) return today;
  return d;
}

Category? _matchByName(String? name, String type, List<Category> categories) {
  if (name == null || name.trim().isEmpty) return null;
  final key = foldVietnamese(name.trim());
  for (final c in categories) {
    if (c.type == type && foldVietnamese(c.name) == key) return c;
  }
  return null;
}

/// Đổi JSON AI trả về cho câu nhập nhanh thành [ParsedTransaction]. Danh mục khớp theo tên,
/// không khớp thì để `categoryId = null` (UI dùng "Khác"). Số tiền không hợp lệ → lỗi.
ParsedTransaction parseAiTransactionJson(
  Map<String, dynamic> json,
  List<Category> categories, {
  required DateTime now,
}) {
  final amount = _positiveAmount(json['amount']);
  if (amount == null) throw _badJson;
  final type = json['type'] == 'income' ? 'income' : 'expense';
  final matched = _matchByName(json['category_name'] as String?, type, categories);
  final category = matched ?? fallbackCategory(type, categories);
  final note = json['note'] is String ? (json['note'] as String).trim() : '';
  return ParsedTransaction(
    amount: amount,
    type: type,
    categoryId: matched?.id,
    categoryName: category?.name,
    date: _validDate(json['date'], now),
    note: note.length > 200 ? note.substring(0, 200) : note,
    confidence: 0.9,
  );
}

/// Đổi JSON hóa đơn thành [ReceiptData]. Ghi chú = tối đa 5 món đầu, cắt ở 200 ký tự.
ReceiptData parseReceiptJson(
  Map<String, dynamic> json,
  List<Category> categories, {
  required DateTime now,
}) {
  final total = _positiveAmount(json['total']);
  if (total == null) throw _badJson;
  final category = _matchByName(json['category_name'] as String?, 'expense', categories) ??
      fallbackCategory('expense', categories);
  final rawItems = json['items'];
  final items = rawItems is List
      ? [for (final i in rawItems) if (i is String && i.trim().isNotEmpty) i.trim()]
      : <String>[];
  var note = items.take(5).join(', ');
  if (items.length > 5) note = '$note, ...';
  if (note.length > 200) note = '${note.substring(0, 197)}...';
  return ReceiptData(
    total: total,
    date: _validDate(json['date'], now),
    categoryId: category?.id,
    note: note,
  );
}

String _categoryList(List<Category> categories, String type) =>
    categories.where((c) => c.type == type).map((c) => c.name).join(', ');

/// Gửi câu người dùng nhập + tên danh mục + ngày hôm nay cho AI.
Future<ParsedTransaction> aiParseTransaction(
  AiClient client,
  String text,
  List<Category> categories, {
  required DateTime now,
}) async {
  final prompt = 'Phân tích câu ghi chép thu chi tiếng Việt sau thành giao dịch. '
      'Hôm nay là ${toIso(now)}. Số tiền bằng đồng (ví dụ 50k = 50000, 1tr5 = 1500000). '
      'type là "expense" (chi) hoặc "income" (thu). category_name phải là MỘT trong các tên: '
      'Chi tiêu: ${_categoryList(categories, 'expense')}. Thu nhập: ${_categoryList(categories, 'income')}. '
      'date dạng yyyy-MM-dd (không nói ngày thì dùng hôm nay). note là phần mô tả ngắn.\n'
      'Câu: """$text"""';
  final json = await client.generateJson(prompt, kParseSchema);
  return parseAiTransactionJson(json, categories, now: now);
}

/// Gửi ảnh hóa đơn (và tên danh mục chi) cho AI.
Future<ReceiptData> aiScanReceipt(
  AiClient client,
  Uint8List imageBytes,
  String mimeType,
  List<Category> categories, {
  required DateTime now,
}) async {
  final prompt = 'Đọc hóa đơn trong ảnh. total là tổng tiền phải trả (đồng, VND). '
      'date dạng yyyy-MM-dd nếu thấy. category_name là MỘT trong: ${_categoryList(categories, 'expense')}. '
      'items là tên các món/hàng, ngắn gọn. Hôm nay là ${toIso(now)}.';
  final json = await client.generateJson(prompt, kReceiptSchema,
      imageBytes: imageBytes, mimeType: mimeType);
  return parseReceiptJson(json, categories, now: now);
}
