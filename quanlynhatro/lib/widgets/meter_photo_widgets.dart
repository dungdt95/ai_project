import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../providers/app_state.dart';
import '../services/ai/gemini_client.dart';
import '../services/ai/meter_ocr_service.dart';
import '../services/ai/meter_scan_coordinator.dart';
import '../services/media_store.dart';

const String kAiPrivacyText =
    'Khi dùng AI, ảnh (công tơ, CCCD, ảnh chụp màn hình giao dịch) sẽ được gửi '
    'lên máy chủ của Google (Gemini) để '
    'đọc thông tin. Với gói miễn phí, Google có thể dùng dữ liệu gửi lên để cải thiện '
    'sản phẩm. Đừng chụp ảnh có thông tin cá nhân nhạy cảm. AI chỉ điền sẵn, '
    'bạn luôn kiểm tra lại trước khi lưu.';

/// Nội dung đồng ý cho tính năng gửi DỮ LIỆU CHỮ (soạn tin, hỏi đáp).
const String kAiDataPrivacyText =
    'Khi dùng tính năng này, dữ liệu phòng/khách/số tiền cần thiết (tên khách, '
    'số phòng, số tiền, ngày tháng - KHÔNG gồm số điện thoại, CCCD) sẽ được gửi '
    'lên máy chủ của Google (Gemini). Với gói miễn phí, Google có thể dùng dữ '
    'liệu gửi lên để cải thiện sản phẩm. AI chỉ gợi ý/đọc dữ liệu, không tự sửa '
    'dữ liệu hay tự gửi tin nhắn.';

/// Hộp thoại đồng ý quyền riêng tư (hiện ở lần dùng AI đầu tiên).
/// Mặc định nói về ảnh; truyền [title]/[message] cho tính năng gửi dữ liệu chữ.
Future<bool> askPrivacyConsent(BuildContext context,
    {String title = 'Gửi ảnh cho AI?', String message = kAiPrivacyText}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Không đồng ý')),
        ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Đồng ý')),
      ],
    ),
  );
  return ok == true;
}

bool get supportsCamera =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// Chọn ảnh từ camera/thư viện và nén (cạnh dài 1024, JPG 80).
/// Trả null nếu người dùng hủy. Hiện snackbar nếu ảnh lỗi.
Future<Uint8List?> pickAndCompress(BuildContext context, ImageSource source,
    {int maxSide = 1024}) async {
  final picked = await ImagePicker().pickImage(source: source);
  if (picked == null) return null;
  try {
    return await compressMeterImage(await picked.readAsBytes(),
        maxSide: maxSide);
  } on GeminiException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
    return null;
  }
}

/// Nút Camera (chỉ điện thoại) + Thư viện; tự nén ảnh, gọi AI và báo kết quả.
class MeterPhotoButtons extends StatefulWidget {
  final MeterType type;
  final int roomId;
  final int month;
  final int year;
  final int? Function() prevReading;
  final double? Function() avgUsage;
  final ValueChanged<MeterCaptureResult> onResult;

  const MeterPhotoButtons({
    super.key,
    required this.type,
    required this.roomId,
    required this.month,
    required this.year,
    required this.prevReading,
    required this.avgUsage,
    required this.onResult,
  });

  @override
  State<MeterPhotoButtons> createState() => _MeterPhotoButtonsState();
}

class _MeterPhotoButtonsState extends State<MeterPhotoButtons> {
  bool _busy = false;
  MeterScanCoordinator? _coord;

  MeterScanCoordinator get _c => _coord ??=
      MeterScanCoordinator(context.read<AppState>().settingsRepo);

  Future<void> _go(ImageSource source) async {
    setState(() => _busy = true);
    try {
      final bytes = await pickAndCompress(context, source);
      if (bytes == null || !mounted) return;
      final res = await _c.process(
        bytes,
        type: widget.type,
        roomId: widget.roomId,
        month: widget.month,
        year: widget.year,
        prevReading: widget.prevReading(),
        avgUsage: widget.avgUsage(),
        askConsent: () => askPrivacyConsent(context),
      );
      if (!mounted) return;
      if (res.message != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(res.message!)));
      }
      widget.onResult(res);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Không xử lý được ảnh. Hãy thử lại.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_busy) {
      return const Padding(
        padding: EdgeInsets.all(10),
        child: SizedBox(
            width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    final water = widget.type == MeterType.water;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (supportsCamera)
          IconButton(
            tooltip: water ? 'Chụp ảnh (thử nghiệm)' : 'Chụp ảnh công tơ',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.photo_camera_outlined),
            onPressed: () => _go(ImageSource.camera),
          ),
        IconButton(
          tooltip: water ? 'Chọn ảnh (thử nghiệm)' : 'Chọn ảnh từ thư viện',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.photo_library_outlined),
          onPressed: () => _go(ImageSource.gallery),
        ),
        if (water)
          const Text('thử nghiệm',
              style: TextStyle(fontSize: 10, color: Colors.grey)),
      ],
    );
  }
}

/// Ảnh nhỏ từ đường dẫn tương đối; chạm để phóng to.
class MeterThumb extends StatelessWidget {
  final String relPath;
  final double size;
  const MeterThumb({super.key, required this.relPath, this.size = 44});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<File>(
      future: MediaStore.instance.resolve(relPath),
      builder: (_, snap) {
        final f = snap.data;
        if (f == null) return SizedBox(width: size, height: size);
        return GestureDetector(
          onTap: () => showMeterImageZoom(context, f),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.file(f,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                    width: size,
                    height: size,
                    color: Colors.grey.shade300,
                    child: const Icon(Icons.broken_image, size: 18))),
          ),
        );
      },
    );
  }
}

void showMeterImageZoom(BuildContext context, File file) {
  showDialog(
    context: context,
    builder: (_) => Dialog(
      insetPadding: const EdgeInsets.all(8),
      child: Stack(
        children: [
          InteractiveViewer(
            maxScale: 6,
            child: Image.file(file,
                errorBuilder: (_, __, ___) => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Không mở được ảnh'))),
          ),
          Positioned(
            right: 0,
            top: 0,
            child: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context)),
          ),
        ],
      ),
    ),
  );
}

/// Khung cảnh báo vàng + lời giải thích (nhiều dòng).
class MeterWarningBox extends StatelessWidget {
  final List<String> warnings;
  final String? note;
  const MeterWarningBox({super.key, required this.warnings, this.note});

  @override
  Widget build(BuildContext context) {
    if (warnings.isEmpty && (note == null || note!.isEmpty)) {
      return const SizedBox.shrink();
    }
    final warn = warnings.isNotEmpty;
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: warn ? Colors.amber.withValues(alpha: 0.18) : Colors.green.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: warn ? Colors.amber.shade700 : Colors.green.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final w in warnings)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded,
                    size: 15, color: Colors.amber.shade800),
                const SizedBox(width: 4),
                Expanded(child: Text(w, style: const TextStyle(fontSize: 12))),
              ],
            ),
          if (note != null && note!.isNotEmpty)
            Text('AI ghi chú: $note',
                style: const TextStyle(fontSize: 11, color: Colors.black54)),
        ],
      ),
    );
  }
}
