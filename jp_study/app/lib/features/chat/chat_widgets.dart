import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../core/widgets/ruby_text.dart';

/// Thẻ hướng dẫn khi chưa có API key (kế hoạch §1.5): cách lấy key + nút nhập key + nút Bot đố offline.
class NoKeyCard extends StatelessWidget {
  const NoKeyCard({super.key, required this.onUseOffline});

  final VoidCallback onUseOffline;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: const ValueKey('no_key_card'),
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      color: Theme.of(context).colorScheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Chưa có API key Gemini', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            const Text(
              'Lấy key miễn phí tại aistudio.google.com (mục "Get API key"), rồi dán vào Cài đặt > AI Sensei. '
              'Trong lúc đó bạn vẫn ôn được với Bot đố offline, không cần mạng.',
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                FilledButton.tonal(
                  key: const ValueKey('no_key_open_settings'),
                  onPressed: () => context.push(Routes.aiSettings),
                  child: const Text('Nhập API key'),
                ),
                OutlinedButton(
                  key: const ValueKey('no_key_use_offline'),
                  onPressed: onUseOffline,
                  child: const Text('Dùng Bot đố offline'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Các chip gợi ý câu hỏi; bấm = gửi đúng câu đó.
class SuggestionChips extends StatelessWidget {
  const SuggestionChips({super.key, required this.suggestions, required this.onPick});

  final List<String> suggestions;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (var i = 0; i < suggestions.length; i++)
            ActionChip(
              key: ValueKey('suggestion_$i'),
              // Mẫu câu Kaiwa có ruby: hiện bằng RubyText; gợi ý thường giữ nguyên Text.
              label: suggestions[i].contains('{') ? RubyText(suggestions[i], lenient: true) : Text(suggestions[i]),
              onPressed: () => onPick(suggestions[i]),
            ),
        ],
      ),
    );
  }
}

/// "Thử lại" và (khi mất mạng/chưa có key) "Chuyển Bot đố offline" sau một lỗi.
class FailureActions extends StatelessWidget {
  const FailureActions({super.key, required this.onRetry, this.onOffline});

  final VoidCallback onRetry;
  final VoidCallback? onOffline;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Wrap(
        spacing: 8,
        children: [
          OutlinedButton.icon(
            key: const ValueKey('chat_retry'),
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Thử lại'),
          ),
          if (onOffline != null)
            FilledButton.tonalIcon(
              key: const ValueKey('chat_to_offline'),
              onPressed: onOffline,
              icon: const Icon(Icons.wifi_off),
              label: const Text('Chuyển Bot đố offline'),
            ),
        ],
      ),
    );
  }
}

/// Ô nhập + nút Gửi; khi đang stream thì thành nút Dừng.
class ChatInputBar extends StatelessWidget {
  const ChatInputBar({
    super.key,
    required this.controller,
    required this.streaming,
    required this.onSend,
    required this.onStop,
    required this.onChanged,
  });

  final TextEditingController controller;
  final bool streaming;
  final ValueChanged<String> onSend;
  final VoidCallback onStop;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('chat_input'),
                controller: controller,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.newline,
                onChanged: (_) => onChanged(),
                decoration: const InputDecoration(
                  hintText: 'Hỏi Sensei...',
                  border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(24))),
                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
              ),
            ),
            const SizedBox(width: 4),
            if (streaming)
              IconButton.filledTonal(
                key: const ValueKey('chat_stop'),
                tooltip: 'Dừng',
                onPressed: onStop,
                icon: const Icon(Icons.stop),
              )
            else
              IconButton.filled(
                key: const ValueKey('chat_send'),
                tooltip: 'Gửi',
                onPressed: controller.text.trim().isEmpty ? null : () => onSend(controller.text),
                icon: const Icon(Icons.send),
              ),
          ],
        ),
      ),
    );
  }
}
