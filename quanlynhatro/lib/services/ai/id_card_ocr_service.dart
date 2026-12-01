import 'dart:typed_data';

import 'gemini_client.dart';

// Thuần Dart (không import flutter) để unit test được.

/// Prompt đọc MẶT TRƯỚC căn cước. Có test snapshot: sửa ở đây phải thử lại
/// với ảnh thật.
const String idCardPrompt =
    '''Bạn đọc thông tin in trên MẶT TRƯỚC của căn cước công dân/chứng minh nhân dân Việt Nam từ ảnh.
Các loại thẻ có thể gặp: CCCD gắn chip (số 12 chữ số), CCCD mẫu cũ (số 12 chữ số), CMND cũ (số 9 chữ số).
Quy tắc:
- Chỉ đọc mặt trước. Nếu ảnh là mặt sau hoặc không phải giấy tờ tùy thân, để các trường là null.
- full_name: Họ và tên in hoa, giữ nguyên dấu tiếng Việt.
- id_number: dãy số của thẻ (12 chữ số với CCCD, 9 chữ số với CMND), chỉ gồm chữ số, không có khoảng trắng.
- birth_date: ngày sinh, định dạng dd/MM/yyyy.
- permanent_address: dòng "Nơi thường trú" (CCCD gắn chip/CCCD cũ) hoặc "Nơi ĐKHK thường trú" (CMND); thẻ không in dòng này thì để null. KHÔNG lấy "Quê quán".
- KHÔNG đoán những gì không nhìn thấy rõ; không đọc được thì để null.
Trả về JSON đúng schema.''';

const Map<String, dynamic> idCardResponseSchema = {
  'type': 'OBJECT',
  'properties': {
    'full_name': {'type': 'STRING', 'nullable': true},
    'id_number': {'type': 'STRING', 'nullable': true},
    'birth_date': {'type': 'STRING', 'nullable': true},
    'permanent_address': {'type': 'STRING', 'nullable': true},
  },
  'required': ['full_name', 'id_number', 'birth_date', 'permanent_address'],
};

class IdCardResult {
  final String? fullName;
  final String? idNumber;
  final DateTime? birthDate;
  final String? permanentAddress;
  final List<String> warnings; // tiếng Việt; rỗng = không có gì đáng ngờ
  final String? model;

  const IdCardResult({
    this.fullName,
    this.idNumber,
    this.birthDate,
    this.permanentAddress,
    this.warnings = const [],
    this.model,
  });

  bool get hasWarnings => warnings.isNotEmpty;
}

/// Phân tích ngày `dd/MM/yyyy` (cũng nhận `-` hoặc `.` làm dấu phân cách).
/// Trả null nếu sai định dạng hoặc ngày không tồn tại (vd 31/02/1990).
DateTime? parseVnDate(String? raw) {
  if (raw == null) return null;
  final m = RegExp(r'^\s*(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{4})\s*$')
      .firstMatch(raw);
  if (m == null) return null;
  final d = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final y = int.parse(m.group(3)!);
  if (y < 1900 || y > 2100 || mo < 1 || mo > 12 || d < 1 || d > 31) return null;
  final dt = DateTime(y, mo, d);
  // DateTime tự "tràn" ngày (31/02 -> 03/03): so lại để loại ngày không có thật.
  if (dt.year != y || dt.month != mo || dt.day != d) return null;
  return dt;
}

/// Số CCCD hợp lệ = đúng 12 chữ số.
bool isValidCccd(String? s) => s != null && RegExp(r'^\d{12}$').hasMatch(s);

/// CMND cũ = đúng 9 chữ số.
bool isValidCmnd9(String? s) => s != null && RegExp(r'^\d{9}$').hasMatch(s);

String? _clean(Object? v) {
  if (v is! String) return null;
  final t = v.trim().replaceAll(RegExp(r'\s+'), ' ');
  return t.isEmpty ? null : t;
}

/// Chuyển JSON của AI thành [IdCardResult] + kiểm tra hợp lý BẰNG CODE
/// (không tin AI). Thuần, test được.
IdCardResult parseIdCardResponse(Map<String, dynamic> json, {String? model}) {
  final warnings = <String>[];

  final name = _clean(json['full_name']);
  if (name == null) {
    warnings.add('Không đọc được họ tên. Hãy nhập tay.');
  }

  final rawNumber = _clean(json['id_number']);
  final digits = rawNumber?.replaceAll(RegExp(r'[\s.\-]'), '');
  String? idNumber;
  if (digits == null || digits.isEmpty) {
    warnings.add('Không đọc được số CCCD/CMND. Hãy nhập tay.');
  } else {
    idNumber = digits;
    if (isValidCccd(digits)) {
      // hợp lệ
    } else if (isValidCmnd9(digits)) {
      warnings.add('Đây là số CMND 9 chữ số (thẻ cũ). Hãy đối chiếu với thẻ.');
    } else {
      warnings.add('Số "$digits" không đủ 12 chữ số của CCCD '
          '(đọc được ${digits.length} ký tự). Hãy đối chiếu với thẻ và sửa lại.');
    }
  }

  final rawBirth = _clean(json['birth_date']);
  DateTime? birth;
  if (rawBirth != null) {
    birth = parseVnDate(rawBirth);
    if (birth == null) {
      warnings.add('Ngày sinh "$rawBirth" không hợp lệ (cần dd/MM/yyyy). '
          'Hãy nhập tay.');
    } else if (birth.isAfter(DateTime.now())) {
      warnings.add('Ngày sinh ở tương lai, có thể đọc sai. Hãy kiểm tra lại.');
      birth = null;
    }
  }

  return IdCardResult(
    fullName: name,
    idNumber: idNumber,
    birthDate: birth,
    permanentAddress: _clean(json['permanent_address']),
    warnings: warnings,
    model: model,
  );
}

class IdCardOcrService {
  final GeminiClient client;
  final String apiKey;
  final List<String> models;

  IdCardOcrService(
      {required this.client, required this.apiKey, required this.models});

  /// Đọc mặt trước thẻ từ ảnh ĐÃ nén. Ảnh chỉ nằm trong bộ nhớ, không lưu.
  /// Ném [GeminiException].
  Future<IdCardResult> readIdCard(Uint8List bytes) async {
    final res = await client.generateJsonFromImage(
      apiKey: apiKey,
      models: models,
      imageBytes: bytes,
      prompt: idCardPrompt,
      responseSchema: idCardResponseSchema,
    );
    return parseIdCardResponse(res.json, model: res.model);
  }
}
