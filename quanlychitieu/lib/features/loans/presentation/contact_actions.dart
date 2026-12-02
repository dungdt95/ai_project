import 'package:flutter/material.dart';
import '../../../services/contact_launcher.dart';

/// Mở trình gọi / SMS; máy không mở được thì báo bằng SnackBar thay vì im lặng.
Future<void> callPhone(BuildContext context, String phone) async {
  final ok = await ContactLauncher.call(phone);
  if (!ok && context.mounted) _fail(context, 'Không mở được ứng dụng gọi điện');
}

Future<void> smsPhone(BuildContext context, String phone, String body) async {
  final ok = await ContactLauncher.sms(phone, body);
  if (!ok && context.mounted) _fail(context, 'Không mở được ứng dụng nhắn tin');
}

void _fail(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

/// Nút Gọi (luôn có khi có SĐT) và SMS nhắc nợ (chỉ truyền [smsBody] với khoản cho vay).
List<Widget> contactActionButtons(BuildContext context, String? phone, {String? smsBody}) {
  if (phone == null || phone.trim().isEmpty) return const [];
  return [
    IconButton(
      icon: const Icon(Icons.call_outlined),
      tooltip: 'Gọi',
      onPressed: () => callPhone(context, phone),
    ),
    if (smsBody != null)
      IconButton(
        icon: const Icon(Icons.sms_outlined),
        tooltip: 'Nhắn tin nhắc nợ',
        onPressed: () => smsPhone(context, phone, smsBody),
      ),
  ];
}
