import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/image/image_picker_service.dart';
import '../../models/chat_message.dart';
import '../shared/ai_gate.dart';
import '../shared/error_view.dart';
import '../shared/photo_image.dart';
import 'chat_controller.dart';

/// Màn Hỏi đáp `/item/:itemId/chat` (PLAN §4.9).
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.itemId});

  final String itemId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  ChatController get _controller =>
      ref.read(chatControllerProvider(widget.itemId).notifier);

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    if (!await ensureAiReady(context, ref) || !mounted) return;
    _input.clear();
    await _controller.send(text);
    _scrollToEnd();
  }

  Future<void> _retry() async {
    if (!await ensureAiReady(context, ref) || !mounted) return;
    await _controller.retry();
    _scrollToEnd();
  }

  Future<void> _attach() async {
    final source = await showModalBottomSheet<PickSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Chụp ảnh'),
              onTap: () => Navigator.pop(ctx, PickSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Chọn từ thư viện'),
              onTap: () => Navigator.pop(ctx, PickSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    final error = await _controller.addDraftPhoto(source);
    if (error != null && mounted) _snack(error);
  }

  Future<void> _confirmClear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá cuộc trò chuyện?'),
        content: const Text(
          'Toàn bộ tin nhắn của hồ sơ này sẽ bị xoá. Ảnh đã đính kèm vẫn nằm trong hồ sơ.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Huỷ'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _controller.clear();
    } on Object catch (e) {
      debugPrint('Không xoá được cuộc trò chuyện: ${e.runtimeType}');
      if (mounted) _snack('Không xoá được cuộc trò chuyện. Hãy thử lại.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = chatControllerProvider(widget.itemId);
    final async = ref.watch(provider);
    final state = async.value;
    ref.listen(provider, (prev, next) {
      if ((prev?.value?.messages.length ?? 0) !=
          (next.value?.messages.length ?? 0)) {
        _scrollToEnd();
      }
    });
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hỏi đáp'),
        actions: [
          if (state != null && state.messages.isNotEmpty)
            IconButton(
              key: const Key('chat_clear'),
              tooltip: 'Xoá cuộc trò chuyện',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: state.sending ? null : _confirmClear,
            ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(
          message: friendlyError(
            e,
            fallback: 'Không tải được cuộc trò chuyện.',
          ),
          onRetry: () => ref.invalidate(provider),
        ),
        data: (s) => Column(
          children: [
            Expanded(
              child: s.messages.isEmpty && !s.sending
                  ? const _EmptyChat()
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.all(12),
                      itemCount: s.messages.length + (s.sending ? 1 : 0),
                      itemBuilder: (context, i) {
                        if (i >= s.messages.length) return const _Typing();
                        return _Bubble(
                          message: s.messages[i],
                          itemId: widget.itemId,
                          photoFiles: s.photoFiles,
                        );
                      },
                    ),
            ),
            if (s.error != null)
              _ErrorBar(
                message: s.error ?? '',
                onRetry: s.hasUnanswered && !s.sending ? _retry : null,
              ),
            _Composer(
              controller: _input,
              state: s,
              onSend: _send,
              onCancel: _controller.cancel,
              onAttach: _attach,
              onRemoveDraft: _controller.removeDraft,
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.chat_bubble_outline,
              size: 48,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text('Hỏi thêm về hồ sơ này', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text(
              'AI biết kết quả phân tích mới nhất. Bạn có thể đính kèm tối đa 2 ảnh '
              'để hỏi cụ thể hơn. Câu trả lời chỉ mang tính tham khảo.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _Typing extends StatelessWidget {
  const _Typing();

  @override
  Widget build(BuildContext context) {
    return const Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 8),
            Text('AI đang trả lời…'),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.itemId,
    required this.photoFiles,
  });

  final ChatMessage message;
  final String itemId;
  final Map<String, String> photoFiles;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mine = message.role == ChatRole.user;
    final hidden = message.isHidden;
    final bg = mine
        ? scheme.primaryContainer
        : hidden
        ? scheme.errorContainer
        : scheme.surfaceContainerHighest;
    final fg = mine
        ? scheme.onPrimaryContainer
        : hidden
        ? scheme.onErrorContainer
        : scheme.onSurface;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.8;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        key: Key('chat_${message.id}'),
        constraints: BoxConstraints(maxWidth: maxWidth),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message.photoIds.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final id in message.photoIds)
                      SizedBox(
                        width: 72,
                        height: 72,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: photoFiles[id] == null
                              ? ColoredBox(
                                  color: scheme.surface,
                                  child: const Icon(
                                    Icons.broken_image_outlined,
                                  ),
                                )
                              : PhotoImage(
                                  itemId: itemId,
                                  fileName: photoFiles[id] ?? '',
                                  cacheWidth: 200,
                                ),
                        ),
                      ),
                  ],
                ),
              ),
            if (hidden)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Icon(Icons.shield_outlined, size: 18, color: fg),
              ),
            Text(message.text, style: TextStyle(color: fg)),
          ],
        ),
      ),
    );
  }
}

class _ErrorBar extends StatelessWidget {
  const _ErrorBar({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      color: scheme.errorContainer,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: scheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
          if (onRetry != null)
            TextButton(
              key: const Key('chat_retry'),
              onPressed: onRetry,
              child: const Text('Gửi lại'),
            ),
        ],
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.state,
    required this.onSend,
    required this.onCancel,
    required this.onAttach,
    required this.onRemoveDraft,
  });

  final TextEditingController controller;
  final ChatState state;
  final VoidCallback onSend;
  final VoidCallback onCancel;
  final VoidCallback onAttach;
  final void Function(int index) onRemoveDraft;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      elevation: 3,
      color: scheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (state.drafts.isNotEmpty)
                SizedBox(
                  height: 64,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final (i, bytes) in state.drafts.indexed)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.memory(
                                  bytes,
                                  width: 64,
                                  height: 64,
                                  fit: BoxFit.cover,
                                  cacheWidth: 200,
                                  errorBuilder: (_, _, _) => SizedBox(
                                    width: 64,
                                    height: 64,
                                    child: Icon(
                                      Icons.broken_image_outlined,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                right: 0,
                                top: 0,
                                child: InkWell(
                                  key: Key('draft_remove_$i'),
                                  onTap: () => onRemoveDraft(i),
                                  child: Icon(
                                    Icons.cancel,
                                    size: 20,
                                    color: scheme.error,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    key: const Key('chat_attach'),
                    tooltip: 'Đính kèm ảnh',
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    onPressed: state.sending ? null : onAttach,
                  ),
                  Expanded(
                    child: TextField(
                      key: const Key('chat_input'),
                      controller: controller,
                      enabled: !state.sending,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 2000,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        hintText: 'Hỏi thêm về hồ sơ này…',
                        counterText: '',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  if (state.sending)
                    IconButton.filledTonal(
                      key: const Key('chat_cancel'),
                      tooltip: 'Huỷ',
                      icon: const Icon(Icons.stop),
                      onPressed: onCancel,
                    )
                  else
                    IconButton.filled(
                      key: const Key('chat_send'),
                      tooltip: 'Gửi',
                      icon: const Icon(Icons.send),
                      onPressed: onSend,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
