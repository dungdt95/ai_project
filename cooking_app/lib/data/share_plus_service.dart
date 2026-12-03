import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'share_service.dart';

class SharePlusService implements ShareService {
  const SharePlusService();

  @override
  Future<void> shareText(String text, {String? subject}) async {
    await SharePlus.instance.share(ShareParams(text: text, subject: subject));
  }

  @override
  Future<void> shareTextFile(
    String fileName,
    String content, {
    String? subject,
  }) async {
    // Ghi vào thư mục tạm để share sheet đọc được; file nằm ngoài vùng người dùng thấy.
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, p.basename(fileName)));
    await file.writeAsString(content, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/json')],
        subject: subject,
      ),
    );
  }
}
