import 'package:share_plus/share_plus.dart';

/// Chia sẻ file ra ứng dụng khác. Bọc `share_plus` để test không nạp plugin.
abstract class ShareService {
  Future<void> shareFile({
    required String path,
    required String mimeType,
    String? subject,
  });
}

class SharePlusShareService implements ShareService {
  const SharePlusShareService();

  @override
  Future<void> shareFile({
    required String path,
    required String mimeType,
    String? subject,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(path, mimeType: mimeType)],
        subject: subject,
      ),
    );
  }
}
