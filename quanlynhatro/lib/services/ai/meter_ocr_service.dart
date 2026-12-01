import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../../utils/meter_label.dart';
import 'gemini_client.dart';

// Thuần Dart (không import flutter) để chạy được bằng `dart run tool/...`.

enum MeterType { electric, water }

/// Prompt đã kiểm chứng 10/10 (docs/meter_samples/prototype). Có test snapshot:
/// sửa ở đây phải chạy lại bộ ảnh mẫu (`dart run tool/eval_meter_ocr.dart`).
const String electricMeterPrompt =
    '''Bạn đọc chỉ số công tơ điện cơ tại Việt Nam từ ảnh.
Quy tắc:
- Chỉ số = các trống số MÀU ĐEN trên nền đen (thường 5 chữ số, hàng 10000..1). BỎ QUA trống số MÀU ĐỎ/viền đỏ ngay sau (hàng 1/10).
- KHÔNG lấy: số trên tem kiểm định (vd 25009, 65713), Số SX/serial, năm sản xuất, thông số 220V/50Hz.
- Nếu một trống đang lăn giữa hai số, lấy số NHỎ hơn (số đang rời đi), và ghi chú.
- Đọc thêm nhãn giấy viết tay dán trên công tơ (vd "T2-1") vào room_label nếu có.
Trả về JSON đúng schema.''';

/// Prompt nước: CHƯA NGHIỆM THU (chưa có ảnh đồng hồ nước thật).
const String waterMeterPrompt =
    '''Bạn đọc chỉ số đồng hồ nước cơ tại Việt Nam từ ảnh.
Quy tắc:
- Chỉ số (m3) = các trống số MÀU ĐEN (thường 4-5 chữ số). BỎ QUA các kim/ô số MÀU ĐỎ (phần lẻ dưới 1 m3).
- KHÔNG lấy: số serial, năm sản xuất, số trên tem kiểm định, thông số kỹ thuật (Q3, DN15...).
- Nếu một trống đang lăn giữa hai số, lấy số NHỎ hơn, và ghi chú.
- Đọc thêm nhãn giấy viết tay dán trên đồng hồ (vd "T2-1") vào room_label nếu có.
Trả về JSON đúng schema.''';

const Map<String, dynamic> meterResponseSchema = {
  'type': 'OBJECT',
  'properties': {
    'reading': {'type': 'INTEGER', 'nullable': true},
    'digits': {'type': 'STRING'},
    'confidence': {
      'type': 'STRING',
      'enum': ['high', 'medium', 'low']
    },
    'room_label': {'type': 'STRING', 'nullable': true},
    'note': {'type': 'STRING', 'nullable': true},
  },
  'required': ['reading', 'digits', 'confidence'],
};

class MeterReadResult {
  final int? reading;
  final String confidence; // high | medium | low
  final String? roomLabel; // đã chuẩn hóa (bỏ khoảng trắng, viết hoa)
  final List<String> warnings; // tiếng Việt; rỗng = không có gì đáng ngờ
  final String? note;
  final String? model; // model đã trả lời

  const MeterReadResult({
    required this.reading,
    required this.confidence,
    this.roomLabel,
    this.warnings = const [],
    this.note,
    this.model,
  });

  bool get hasWarnings => warnings.isNotEmpty;
}

/// Kiểm tra hợp lý BẰNG CODE (không tin AI). Trả danh sách cảnh báo tiếng Việt.
/// - [reading] null -> không đọc được
/// - [reading] < [prevReading] -> nhỏ hơn số cũ
/// - tiêu thụ > 2.5 lần [avgUsage] (khi avgUsage > 0) -> tăng bất thường
/// - [confidence] == 'low' -> AI không chắc
List<String> checkMeterReading({
  required int? reading,
  int? prevReading,
  double? avgUsage,
  String? confidence,
}) {
  final w = <String>[];
  if (reading == null) {
    w.add('AI không đọc được chỉ số. Hãy nhập tay.');
    return w;
  }
  if (prevReading != null && reading < prevReading) {
    w.add('Số đọc được ($reading) nhỏ hơn số cũ ($prevReading). '
        'Có thể đọc sai hoặc đồng hồ đã thay/quay vòng, hãy kiểm tra lại.');
  } else if (prevReading != null && avgUsage != null && avgUsage > 0) {
    final used = reading - prevReading;
    if (used > avgUsage * 2.5) {
      w.add('Tiêu thụ $used cao bất thường (gấp ${(used / avgUsage).toStringAsFixed(1)} '
          'lần mức trung bình ${avgUsage.toStringAsFixed(0)}). Hãy kiểm tra lại số.');
    }
  }
  if (confidence == 'low') {
    w.add('AI không chắc chắn về kết quả, hãy đối chiếu với ảnh.');
  }
  return w;
}

/// Nén ảnh gửi AI/lưu trữ: cạnh dài tối đa [maxSide] px (mặc định 1024), JPG 80%,
/// đã xoay theo EXIF.
/// Chạy trong Isolate để không đứng UI.
Future<Uint8List> compressMeterImage(Uint8List bytes, {int maxSide = 1024}) =>
    Isolate.run(() => _compressSync(bytes, maxSide));

Uint8List _compressSync(Uint8List bytes, int maxSide) {
  img.Image? decoded;
  try {
    decoded = img.decodeImage(bytes);
  } catch (_) {
    decoded = null; // dữ liệu hỏng
  }
  if (decoded == null) {
    throw GeminiException(GeminiErrorKind.badInput,
        'Không đọc được file ảnh này. Hãy chọn ảnh JPG hoặc PNG.');
  }
  var image = img.bakeOrientation(decoded);
  if (image.width > maxSide || image.height > maxSide) {
    image = image.width >= image.height
        ? img.copyResize(image, width: maxSide)
        : img.copyResize(image, height: maxSide);
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 80));
}

class MeterOcrService {
  final GeminiClient client;
  final String apiKey;
  final List<String> models;

  MeterOcrService(
      {required this.client, required this.apiKey, required this.models});

  /// Đọc chỉ số từ ảnh ĐÃ nén ([compressMeterImage]).
  /// Ném [GeminiException]; loại `temporary` -> UI đưa vào hàng đợi.
  Future<MeterReadResult> readMeter(
    Uint8List bytes,
    MeterType type, {
    int? prevReading,
    double? avgUsage,
  }) async {
    final res = await client.generateJsonFromImage(
      apiKey: apiKey,
      models: models,
      imageBytes: bytes,
      prompt: type == MeterType.electric ? electricMeterPrompt : waterMeterPrompt,
      responseSchema: meterResponseSchema,
    );
    return parseMeterResponse(res.json,
        model: res.model, prevReading: prevReading, avgUsage: avgUsage);
  }
}

/// Chuyển JSON của AI thành [MeterReadResult] + kiểm tra hợp lý. Thuần, test được.
MeterReadResult parseMeterResponse(
  Map<String, dynamic> json, {
  String? model,
  int? prevReading,
  double? avgUsage,
}) {
  final rawReading = json['reading'];
  final int? reading = rawReading is num ? rawReading.toInt() : null;
  final conf = (json['confidence'] as String?) ?? 'low';
  final label = normalizeMeterLabel(json['room_label'] as String?);
  final note = (json['note'] as String?)?.trim();
  return MeterReadResult(
    reading: reading,
    confidence: conf,
    roomLabel: label.isEmpty ? null : label,
    warnings: checkMeterReading(
      reading: reading,
      prevReading: prevReading,
      avgUsage: avgUsage,
      confidence: conf,
    ),
    note: (note == null || note.isEmpty) ? null : note,
    model: model,
  );
}
