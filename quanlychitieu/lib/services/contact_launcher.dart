import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/utils/formatters.dart';

/// Gọi điện / nhắn SMS qua ứng dụng của máy. Mọi hàm trả `false` thay vì ném lỗi khi máy
/// không mở được (không có SIM, không có app SMS...) để UI hiện SnackBar.
class ContactLauncher {
  /// Giữ chữ số và dấu `+` đầu số; bỏ khoảng trắng, chấm, gạch, ngoặc.
  static String cleanPhone(String phone) {
    final trimmed = phone.trim();
    final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    return trimmed.startsWith('+') ? '+$digits' : digits;
  }

  static Uri telUri(String phone) => Uri(scheme: 'tel', path: cleanPhone(phone));

  /// Dựng chuỗi tay vì `Uri(queryParameters:)` mã hóa dấu cách thành `+`, nhiều app SMS
  /// hiện nguyên dấu `+` trong nội dung.
  static Uri smsUri(String phone, String body) =>
      Uri.parse('sms:${cleanPhone(phone)}?body=${Uri.encodeComponent(body)}');

  /// Nội dung SMS nhắc nợ lịch sự (chỉ dùng cho khoản cho vay).
  static String debtReminderText({
    required String name,
    required double remaining,
    required String dueDate,
  }) =>
      'Chào $name, mình nhắc nhẹ khoản còn lại ${formatCurrency(remaining)} '
      '(hạn ${formatDateFromString(dueDate)}). Khi nào tiện bạn gửi giúp mình nhé, cảm ơn bạn!';

  static Future<bool> call(String phone) => _launch(telUri(phone));

  static Future<bool> sms(String phone, String body) => _launch(smsUri(phone, body));

  static Future<bool> _launch(Uri uri) async {
    try {
      return await launchUrl(uri);
    } catch (e) {
      debugPrint('Mở ứng dụng ngoài thất bại: ${e.runtimeType}');
      return false;
    }
  }
}
