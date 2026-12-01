import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../providers/app_state.dart';
import '../services/ai/ai_config_service.dart';
import '../services/ai/ai_feature_flags.dart';
import 'meter_photo_widgets.dart';

/// Đọc cấu hình AI + 3 công tắc để quyết định hiện/ẩn nút AI.
/// Lỗi đọc cấu hình -> coi như tắt hết (màn hình giữ nguyên như chưa có AI).
Future<AiFeatureFlags> loadAiFlags(BuildContext context) async {
  try {
    return await AiConfigService(context.read<AppState>().settingsRepo)
        .getFeatureFlags();
  } catch (_) {
    return AiFeatureFlags.off;
  }
}

/// Đảm bảo đã đồng ý quyền riêng tư gửi dữ liệu chữ lên Google (hỏi lần đầu).
Future<bool> ensureDataConsent(BuildContext context) async {
  final config = AiConfigService(context.read<AppState>().settingsRepo);
  if (await config.hasConsent()) return true;
  if (!context.mounted) return false;
  final ok = await askPrivacyConsent(context,
      title: 'Gửi dữ liệu cho AI?', message: kAiDataPrivacyText);
  if (!ok) return false;
  await config.recordConsent();
  return true;
}

const String kIdCardPrivacyWarning =
    'Ảnh CCCD sẽ được gửi lên Google Gemini để đọc thông tin. Nếu dùng key '
    'gói miễn phí, Google có thể dùng dữ liệu này để cải thiện sản phẩm. '
    'Ảnh KHÔNG được lưu trong máy này; app chỉ điền sẵn thông tin vào form '
    'và bạn kiểm tra lại trước khi lưu.';

/// Hộp thoại trước khi chụp CCCD: phải tick "khách đã đồng ý" mới được chọn
/// nguồn ảnh. Trả nguồn ảnh được chọn, hoặc null nếu hủy.
Future<ImageSource?> askIdCardConsent(BuildContext context) {
  return showDialog<ImageSource>(
    context: context,
    builder: (ctx) {
      var agreed = false;
      return StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Quét CCCD bằng AI'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(kIdCardPrivacyWarning,
                    style: TextStyle(fontSize: 13)),
                const SizedBox(height: 8),
                CheckboxListTile(
                  value: agreed,
                  onChanged: (v) => setLocal(() => agreed = v ?? false),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                      'Khách thuê đã đồng ý cho chụp và xử lý ảnh CCCD',
                      style: TextStyle(fontSize: 14)),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Hủy')),
            TextButton(
              onPressed:
                  agreed ? () => Navigator.pop(ctx, ImageSource.gallery) : null,
              child: const Text('Chọn ảnh'),
            ),
            if (supportsCamera)
              ElevatedButton(
                onPressed:
                    agreed ? () => Navigator.pop(ctx, ImageSource.camera) : null,
                child: const Text('Chụp ảnh'),
              ),
          ],
        ),
      );
    },
  );
}
