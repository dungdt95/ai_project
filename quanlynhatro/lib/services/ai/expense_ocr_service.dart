import 'dart:typed_data';

import '../../models/expense.dart';
import 'gemini_client.dart';
import 'id_card_ocr_service.dart' show parseVnDate;

// Thuần Dart (không import flutter) để unit test được.

/// Prompt đọc hóa đơn/biên lai chi phí. Sửa ở đây phải thử lại với ảnh thật.
const String expenseReceiptPrompt =
    '''Bạn đọc hóa đơn hoặc biên lai chi phí nhà trọ ở Việt Nam từ ảnh (hóa đơn điện, nước, internet, phiếu sửa chữa, biên lai tiền thuê nhà...).
Quy tắc:
- amount: TỔNG SỐ TIỀN PHẢI TRẢ (đồng), chỉ gồm chữ số, bỏ dấu chấm/phẩy ngăn cách hàng nghìn. Ưu tiên dòng "Tổng cộng"/"Tổng tiền thanh toán".
- date: ngày lập hóa đơn hoặc ngày thanh toán, định dạng dd/MM/yyyy.
- category: một trong electric_total (hóa đơn tiền điện), water_total (hóa đơn tiền nước), internet, repair (sửa chữa, vật tư), rent_cost (tiền thuê nhà), other. Không chắc thì để other.
- title: tên ngắn gọn của khoản chi, tiếng Việt (ví dụ "Tiền điện tháng 11").
- meter_used: chỉ với hóa đơn điện/nước, là điện năng tiêu thụ (kWh) hoặc lượng nước tiêu thụ (m3) ghi trên hóa đơn, số nguyên. Không có thì null.
- KHÔNG đoán những gì không nhìn thấy rõ; không đọc được thì để null.
Trả về JSON đúng schema.''';

const Map<String, dynamic> expenseResponseSchema = {
  'type': 'OBJECT',
  'properties': {
    'amount': {'type': 'INTEGER', 'nullable': true},
    'date': {'type': 'STRING', 'nullable': true},
    'category': {'type': 'STRING', 'nullable': true},
    'title': {'type': 'STRING', 'nullable': true},
    'meter_used': {'type': 'INTEGER', 'nullable': true},
  },
  'required': ['amount', 'date', 'category', 'title', 'meter_used'],
};

/// Số tiền tối đa coi là hợp lý cho 1 khoản chi (đồng).
const int kMaxReasonableExpense = 1000000000;

/// Số kWh / m³ tối đa coi là hợp lý trên 1 hóa đơn nhà nước.
const int kMaxReasonableMeterUsed = 10000000;

class ExpenseScanResult {
  final int? amount;
  final DateTime? date;
  final String? category; // đã kiểm tra thuộc [ExpenseCategory.all]
  final String? title;
  final int? meterUsed;
  final List<String> warnings; // tiếng Việt; rỗng = không có gì đáng ngờ
  final String? model;

  const ExpenseScanResult({
    this.amount,
    this.date,
    this.category,
    this.title,
    this.meterUsed,
    this.warnings = const [],
    this.model,
  });

  bool get hasWarnings => warnings.isNotEmpty;
}

String? _clean(Object? v) {
  if (v is! String) return null;
  final t = v.trim().replaceAll(RegExp(r'\s+'), ' ');
  return t.isEmpty ? null : t;
}

int? _toInt(Object? v) {
  if (v is int) return v;
  if (v is num) return v.round();
  if (v is String) {
    final digits = v.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.isEmpty ? null : int.tryParse(digits);
  }
  return null;
}

/// Chuyển JSON của AI thành [ExpenseScanResult] + kiểm tra hợp lý BẰNG CODE
/// (không tin AI). [today] chỉ để test. Thuần, test được.
ExpenseScanResult parseExpenseResponse(Map<String, dynamic> json,
    {String? model, DateTime? today}) {
  final warnings = <String>[];
  final now = today ?? DateTime.now();

  int? amount = _toInt(json['amount']);
  if (amount == null) {
    warnings.add('Không đọc được số tiền. Hãy nhập tay.');
  } else if (amount <= 0) {
    warnings.add('Số tiền đọc được không hợp lệ. Hãy nhập tay.');
    amount = null;
  } else if (amount > kMaxReasonableExpense) {
    warnings.add('Số tiền $amountđ lớn bất thường, có thể đọc sai. '
        'Hãy đối chiếu với hóa đơn.');
    amount = null;
  }

  final rawDate = _clean(json['date']);
  DateTime? date;
  if (rawDate != null) {
    date = parseVnDate(rawDate);
    if (date == null) {
      warnings.add('Ngày "$rawDate" không hợp lệ (cần dd/MM/yyyy). '
          'Hãy chọn ngày.');
    } else if (date.isAfter(DateTime(now.year, now.month, now.day + 1))) {
      warnings.add('Ngày trên hóa đơn ở tương lai, có thể đọc sai. '
          'Hãy kiểm tra lại.');
      date = null;
    }
  }

  final rawCat = _clean(json['category']);
  String? category;
  if (ExpenseCategory.isValid(rawCat)) {
    category = rawCat;
  } else if (rawCat != null) {
    category = ExpenseCategory.other;
  }

  var meter = _toInt(json['meter_used']);
  if (meter != null) {
    if (category == null || !ExpenseCategory.hasMeter(category)) {
      meter = null; // chỉ điện/nước tổng mới có số tiêu thụ
    } else if (meter <= 0 || meter > kMaxReasonableMeterUsed) {
      warnings.add('Số tiêu thụ trên hóa đơn không hợp lý. Hãy nhập tay.');
      meter = null;
    }
  }

  return ExpenseScanResult(
    amount: amount,
    date: date,
    category: category,
    title: _clean(json['title']),
    meterUsed: meter,
    warnings: warnings,
    model: model,
  );
}

class ExpenseOcrService {
  final GeminiClient client;
  final String apiKey;
  final List<String> models;

  ExpenseOcrService(
      {required this.client, required this.apiKey, required this.models});

  /// Đọc biên lai từ ảnh ĐÃ nén. Ném [GeminiException].
  Future<ExpenseScanResult> readReceipt(Uint8List bytes) async {
    final res = await client.generateJsonFromImage(
      apiKey: apiKey,
      models: models,
      imageBytes: bytes,
      prompt: expenseReceiptPrompt,
      responseSchema: expenseResponseSchema,
    );
    return parseExpenseResponse(res.json, model: res.model);
  }
}
