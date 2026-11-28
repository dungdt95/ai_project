import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/m12_providers.dart';
import '../../app/router.dart';
import '../../data/chat/chat_models.dart';
import '../../data/progress_db/progress_database.dart';
import 'chat_launcher.dart';

String chatModeLabel(String mode) => switch (mode) {
  ChatMode.sensei => 'Hỏi Sensei',
  ChatMode.free => 'Hỏi tự do',
  ChatMode.mistakeDrill => 'Đố nhanh Sổ lỗi sai',
  ChatMode.sentenceCoach => 'Sentence Coach',
  ChatMode.kaiwa => 'Kaiwa',
  _ => mode,
};

IconData chatModeIcon(String mode) => switch (mode) {
  ChatMode.sensei => Icons.support_agent,
  ChatMode.free => Icons.chat_bubble_outline,
  ChatMode.mistakeDrill => Icons.quiz_outlined,
  _ => Icons.forum_outlined,
};

/// "Chat ôn tập": danh sách phiên (mới nhất trước), đổi tên, xoá, tạo phiên mới. Chưa có key hoặc lần gọi AI
/// gần nhất lỗi mạng thì đề xuất Bot đố offline (M12.8).
class ChatListScreen extends ConsumerWidget {
  const ChatListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions = ref.watch(chatSessionsProvider);
    final keyState = ref.watch(apiKeyProvider);
    final needsOffline = (!keyState.isLoading && !ref.watch(hasApiKeyProvider)) || ref.watch(chatNetworkFailedProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Chat ôn tập')),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('chat_new_button'),
        onPressed: () => context.push(Routes.chatModes),
        icon: const Icon(Icons.add_comment_outlined),
        label: const Text('Chat mới'),
      ),
      body: Column(
        children: [
          if (needsOffline)
            Card(
              key: const ValueKey('chat_offline_suggest'),
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              color: Theme.of(context).colorScheme.tertiaryContainer,
              child: ListTile(
                leading: const Icon(Icons.wifi_off),
                title: const Text('Chưa dùng được Sensei AI'),
                subtitle: const Text(
                  'Chưa có API key hoặc mất kết nối. Bạn vẫn ôn được với Bot đố offline (không cần mạng).',
                ),
                trailing: FilledButton.tonal(
                  key: const ValueKey('chat_offline_start'),
                  onPressed: () => openDrillChat(context, ref),
                  child: const Text('Đố offline'),
                ),
              ),
            ),
          Expanded(
            child: sessions.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Không đọc được lịch sử chat: $e')),
              data: (list) => list.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Chưa có cuộc trò chuyện nào. Bấm "Chat mới" để hỏi Sensei hoặc đố nhanh.',
                          key: ValueKey('chat_empty'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.separated(
                      key: const ValueKey('chat_list'),
                      padding: const EdgeInsets.only(bottom: 88),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) => _SessionTile(session: list[i]),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SessionTile extends ConsumerWidget {
  const _SessionTile({required this.session});

  final ChatSessionRow session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final when = DateTime.fromMillisecondsSinceEpoch(session.updatedAt, isUtc: true).toLocal();
    final stamp =
        '${when.day.toString().padLeft(2, '0')}/${when.month.toString().padLeft(2, '0')} '
        '${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}';
    return ListTile(
      key: ValueKey('chat_session_${session.id}'),
      leading: Icon(chatModeIcon(session.mode)),
      title: Text(session.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text('${chatModeLabel(session.mode)} · $stamp'),
      onTap: () => context.push(Routes.chatSession(session.id)),
      trailing: PopupMenuButton<String>(
        key: ValueKey('chat_menu_${session.id}'),
        onSelected: (v) async {
          if (v == 'rename') {
            await _rename(context, ref);
          } else {
            await ref.read(chatRepositoryProvider).deleteSession(session.id);
          }
        },
        itemBuilder: (_) => [
          PopupMenuItem(key: ValueKey('chat_rename_${session.id}'), value: 'rename', child: const Text('Đổi tên')),
          PopupMenuItem(key: ValueKey('chat_delete_${session.id}'), value: 'delete', child: const Text('Xoá')),
        ],
      ),
    );
  }

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final c = TextEditingController(text: session.title);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đổi tên cuộc trò chuyện'),
        content: TextField(key: const ValueKey('chat_rename_field'), controller: c, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
          FilledButton(
            key: const ValueKey('chat_rename_ok'),
            onPressed: () => Navigator.pop(ctx, c.text),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    if (name != null) await ref.read(chatRepositoryProvider).renameSession(session.id, name);
  }
}
