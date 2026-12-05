import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Mở liên kết ngoài (nguồn tham khảo của giá). Widget chỉ dùng qua interface này.
abstract class LinkOpener {
  /// true khi mở được. Chỉ chấp nhận http/https.
  Future<bool> open(String url);
}

class UrlLauncherOpener implements LinkOpener {
  const UrlLauncherOpener();

  @override
  Future<bool> open(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty) {
      return false;
    }
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Object catch (e) {
      debugPrint('Không mở được liên kết: ${e.runtimeType}');
      return false;
    }
  }
}
