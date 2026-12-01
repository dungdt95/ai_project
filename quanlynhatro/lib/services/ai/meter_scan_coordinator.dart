import 'dart:typed_data';

import '../../repositories/settings_repository.dart';
import '../media_store.dart';
import 'ai_config_service.dart';
import 'gemini_client.dart';
import 'meter_ocr_service.dart';
import 'pending_scan_queue.dart';

/// Kết quả một lần chụp/chọn ảnh công tơ.
class MeterCaptureResult {
  /// Đường dẫn tương đối của ảnh đã lưu (meters/... hoặc pending/...).
  final String imagePath;

  /// Kết quả AI; null nếu chưa đọc (AI tắt, bị từ chối, lỗi, hoặc đã xếp hàng chờ).
  final MeterReadResult? read;

  /// Ảnh đã được đưa vào hàng đợi "quét sau".
  final bool queued;

  /// Thông báo (tiếng Việt) để hiện cho người dùng, nếu có.
  final String? message;

  const MeterCaptureResult({
    required this.imagePath,
    this.read,
    this.queued = false,
    this.message,
  });
}

/// Điều phối: nén ảnh -> (đồng ý quyền riêng tư) -> AI -> lưu ảnh / xếp hàng chờ.
/// AI chỉ trả gợi ý; không ghi DB hóa đơn.
class MeterScanCoordinator {
  final AiConfigService config;
  final MediaStore media;
  final PendingScanQueue queue;
  final GeminiClient client;

  MeterScanCoordinator._(this.config, this.media, this.queue, this.client);

  factory MeterScanCoordinator(SettingsRepository settings,
      {MediaStore? media, GeminiClient? client}) {
    return MeterScanCoordinator._(
      AiConfigService(settings),
      media ?? MediaStore.instance,
      PendingScanQueue(
        read: () => settings.get(PendingScanQueue.settingsKey),
        write: (v) => settings.set(PendingScanQueue.settingsKey, v),
      ),
      client ?? GeminiClient(),
    );
  }

  /// Trung bình tiêu thụ (chỉ tính các kỳ > 0); null nếu chưa có dữ liệu.
  static double? averageUsage(Iterable<int> usages) {
    final v = usages.where((u) => u > 0).toList();
    if (v.isEmpty) return null;
    return v.reduce((a, b) => a + b) / v.length;
  }

  static String _suffix(MeterType t) => t == MeterType.electric ? 'elec' : 'water';

  static String monthDir(int month, int year) =>
      'meters/${year}_${month.toString().padLeft(2, '0')}';

  /// Lưu ảnh đã nén vào media/meters/<năm_tháng>/r<phòng>_<elec|water>_<stamp>.jpg
  /// Tên file DUY NHẤT mỗi lần chụp: nếu ghi đè cùng tên, `Image.file` dùng
  /// cache theo đường dẫn và có thể hiện ảnh CŨ khi chụp lại (sai bằng chứng).
  Future<String> saveMeterImage(
          Uint8List bytes, int roomId, MeterType t, int month, int year) =>
      media.saveImage(bytes, monthDir(month, year),
          fileName: meterImageFileName(
              roomId, t, DateTime.now().microsecondsSinceEpoch));

  static String meterImageFileName(int roomId, MeterType t, int stamp) =>
      'r${roomId}_${_suffix(t)}_$stamp.jpg';

  Future<PendingScan> queueImage(Uint8List bytes, int? roomId, MeterType t,
      int month, int year) async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final path = await media.saveImage(bytes, 'pending',
        fileName: '${stamp}_${roomId ?? 'x'}_${_suffix(t)}.jpg');
    final item = PendingScan(
      id: '$stamp',
      imagePath: path,
      roomId: roomId,
      meterType: t,
      month: month,
      year: year,
      createdAt: DateTime.now(),
    );
    await queue.add(item);
    return item;
  }

  /// AI đã bật và có key?
  Future<bool> aiReady() => config.isReady();

  /// Đảm bảo đã đồng ý quyền riêng tư; hỏi qua [askConsent] nếu chưa.
  Future<bool> ensureConsent(Future<bool> Function() askConsent) async {
    if (await config.hasConsent()) return true;
    if (!await askConsent()) return false;
    await config.recordConsent();
    return true;
  }

  /// Gọi AI đọc một ảnh ĐÃ NÉN. Ném [GeminiException].
  Future<MeterReadResult> read(Uint8List compressed, MeterType t,
      {int? prevReading, double? avgUsage}) async {
    final key = await config.getApiKey();
    if (key == null) {
      throw GeminiException(GeminiErrorKind.notConfigured,
          'Chưa nhập API key. Vào Cài đặt > Trợ lý AI để nhập.');
    }
    final svc = MeterOcrService(
        client: client, apiKey: key, models: await config.getModels());
    return svc.readMeter(compressed, t,
        prevReading: prevReading, avgUsage: avgUsage);
  }

  /// Luồng cho một phòng đã biết: đọc AI; lỗi tạm -> lưu `media/pending/`
  /// + xếp hàng; AI tắt/không đồng ý/lỗi key -> chỉ lưu ảnh.
  Future<MeterCaptureResult> process(
    Uint8List compressed, {
    required MeterType type,
    required int roomId,
    required int month,
    required int year,
    int? prevReading,
    double? avgUsage,
    required Future<bool> Function() askConsent,
  }) async {
    if (!await aiReady()) {
      final path = await saveMeterImage(compressed, roomId, type, month, year);
      return MeterCaptureResult(
          imagePath: path,
          message: 'Đã lưu ảnh. Bật Trợ lý AI trong Cài đặt để tự đọc số.');
    }
    if (!await ensureConsent(askConsent)) {
      final path = await saveMeterImage(compressed, roomId, type, month, year);
      return MeterCaptureResult(
          imagePath: path, message: 'Đã lưu ảnh, chưa gửi cho AI.');
    }
    try {
      final r = await read(compressed, type,
          prevReading: prevReading, avgUsage: avgUsage);
      final path = await saveMeterImage(compressed, roomId, type, month, year);
      return MeterCaptureResult(imagePath: path, read: r);
    } on GeminiException catch (e) {
      if (e.isTemporary) {
        final item = await queueImage(compressed, roomId, type, month, year);
        return MeterCaptureResult(
            imagePath: item.imagePath,
            queued: true,
            message:
                'AI chưa đọc được lúc này. Đã lưu ảnh vào hàng chờ, bạn có thể '
                'quét lại sau bằng nút "Quét ảnh chờ".');
      }
      final path = await saveMeterImage(compressed, roomId, type, month, year);
      return MeterCaptureResult(imagePath: path, message: e.message);
    }
  }
}
