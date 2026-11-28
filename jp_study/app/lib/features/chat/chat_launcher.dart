import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/m12_providers.dart';
import '../../app/router.dart';
import '../../data/chat/chat_context_loader.dart' show senseiTitleFor;
import '../../data/chat/chat_context_ref.dart';
import '../../data/chat/chat_models.dart';

/// Tạo phiên "Hỏi Sensei" gắn với một mục học rồi mở màn chat. Tin mở đầu là `system_note` (không gửi lên API).
/// [what] là tên ngắn của mục (vd mẫu ngữ pháp) dùng làm tiêu đề phiên.
Future<void> openSenseiChat(BuildContext context, WidgetRef ref, ChatContextRef target, {String? what}) async {
  final repo = ref.read(chatRepositoryProvider);
  final id = await repo.createSession(mode: ChatMode.sensei, title: senseiTitleFor(what), contextUid: target.encode());
  await repo.addMessage(
    id,
    role: ChatRole.systemNote,
    content: what == null || what.trim().isEmpty
        ? 'Hỏi Sensei về mục đang xem. Chọn một gợi ý bên dưới hoặc gõ câu hỏi của bạn.'
        : 'Hỏi Sensei về 「${what.trim()}」. Chọn một gợi ý bên dưới hoặc gõ câu hỏi của bạn.',
  );
  if (context.mounted) await context.push(Routes.chatSession(id));
}

/// Tạo phiên hỏi tự do rồi mở màn chat.
Future<void> openFreeChat(BuildContext context, WidgetRef ref) async {
  final id = await ref.read(chatRepositoryProvider).createSession(mode: ChatMode.free, title: 'Hỏi tự do');
  if (context.mounted) await context.push(Routes.chatSession(id));
}

/// Tạo phiên Bot đố offline rồi mở. [replace] = thay màn hiện tại (khi chuyển từ phiên AI bị lỗi).
Future<void> openDrillChat(BuildContext context, WidgetRef ref, {bool replace = false}) async {
  final id = await ref
      .read(chatRepositoryProvider)
      .createSession(mode: ChatMode.mistakeDrill, title: 'Đố nhanh Sổ lỗi sai');
  if (!context.mounted) return;
  if (replace) {
    context.pushReplacement(Routes.chatSession(id));
  } else {
    await context.push(Routes.chatSession(id));
  }
}

/// Nút "Hỏi Sensei" dùng ở các điểm vào (ngữ pháp, kết quả thi, Sổ lỗi sai, bài tập).
class AskSenseiButton extends ConsumerWidget {
  const AskSenseiButton({super.key, required this.target, this.what, this.compact = false});

  final ChatContextRef target;
  final String? what;

  /// Dạng icon (cho AppBar/hàng chật).
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void open() => openSenseiChat(context, ref, target, what: what);
    return compact
        ? IconButton(icon: const Icon(Icons.support_agent), tooltip: 'Hỏi Sensei', onPressed: open)
        : TextButton.icon(
            icon: const Icon(Icons.support_agent, size: 18),
            label: const Text('Hỏi Sensei'),
            onPressed: open,
          );
  }
}
