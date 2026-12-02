import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jpack_core/jpack_core.dart' show stripRubyLenient;

import '../../app/m12_providers.dart';
import '../../app/m13_providers.dart';
import '../../data/chat/chat_context_loader.dart' show suggestionsFor;
import '../../data/chat/chat_context_ref.dart';
import '../../data/chat/chat_controller.dart';
import '../../data/chat/chat_models.dart';
import '../../data/chat/prompts.dart' show kaiwaFinishRequest, kaiwaHintRequest;
import '../../data/progress_db/progress_database.dart';
import 'chat_bubble.dart';
import 'chat_launcher.dart';
import 'chat_mode_actions.dart';
import 'chat_widgets.dart';
import 'drill_chat_view.dart';

/// Màn chat của một phiên: AI Sensei (`sensei`/`free`) hoặc Bot đố offline (`mistake_drill`).
class ChatScreen extends ConsumerWidget {
  const ChatScreen({super.key, required this.sessionId});

  final int sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(chatSessionProvider(sessionId));
    return session.when(
      loading: () => Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: Center(child: Text('Không mở được phiên chat: $e')),
      ),
      data: (s) {
        if (s == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Chat ôn tập')),
            body: const Center(child: Text('Không tìm thấy phiên chat này (có thể đã bị xoá).')),
          );
        }
        return s.mode == ChatMode.mistakeDrill ? DrillChatView(session: s) : AiChatView(session: s);
      },
    );
  }
}

/// Khung chat với AI: danh sách tin, stream từng chữ, Dừng, Thử lại, gợi ý, chuyển Bot đố offline.
class AiChatView extends ConsumerStatefulWidget {
  const AiChatView({super.key, required this.session});

  final ChatSessionRow session;

  @override
  ConsumerState<AiChatView> createState() => _AiChatViewState();
}

class _AiChatViewState extends ConsumerState<AiChatView> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  int get _id => widget.session.id;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
  });

  Future<void> _send(String text) async {
    final t = text.trim();
    if (t.isEmpty) return;
    _input.clear();
    setState(() {});
    await ref.read(chatControllerProvider(_id).notifier).send(t);
  }

  /// Sentence Coach: đổi sang mục khác trong cùng phiên.
  Future<void> _coachNext() async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await ref.read(coachServiceProvider).next(_id);
    ref.invalidate(chatSessionProvider(_id));
    if (!ok) {
      messenger.showSnackBar(const SnackBar(content: Text('Chưa có mục nào khác để luyện.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final msgs = ref.watch(chatMessagesProvider(_id)).asData?.value ?? const <ChatMessageRow>[];
    final state = ref.watch(chatControllerProvider(_id));
    final hasKey = ref.watch(hasApiKeyProvider);
    final keyLoading = ref.watch(apiKeyProvider).isLoading;
    final networkFailed = ref.watch(chatNetworkFailedProvider);
    final ctl = ref.read(chatControllerProvider(_id).notifier);
    final session = ref.watch(chatSessionProvider(_id)).asData?.value ?? widget.session;
    final last = msgs.isEmpty ? null : msgs.last;
    final lastFailed = last != null && !state.streaming && _isFailure(last, msgs);
    final coach = session.mode == ChatMode.sentenceCoach;
    final noUserYet = !msgs.any((m) => m.role == ChatRole.user);
    final suggestions = suggestionsFor(session.mode, ChatContextRef.parse(session.contextUid));
    _toBottom();

    return Scaffold(
      appBar: AppBar(title: Text(session.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: Column(
        children: [
          if (!keyLoading && !hasKey) NoKeyCard(onUseOffline: () => openDrillChat(context, ref, replace: true)),
          Expanded(
            child: ListView(
              key: const ValueKey('chat_messages'),
              controller: _scroll,
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                for (final m in msgs)
                  ChatBubble(
                    id: m.id,
                    role: m.role,
                    text: m.content,
                    status: m.status,
                    speakable: true,
                    coachMode: coach,
                  ),
                if (state.streaming && state.streamingText.isNotEmpty)
                  ChatBubble(
                    id: null,
                    role: ChatRole.assistant,
                    text: state.streamingText,
                    status: ChatStatus.done,
                    coachMode: coach,
                  ),
                if (state.streaming && state.streamingText.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        key: ValueKey('chat_waiting'),
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
                if (noUserYet && !state.streaming && suggestions.isNotEmpty)
                  SuggestionChips(suggestions: suggestions, onPick: (s) => _send(stripRubyLenient(s))),
                if (lastFailed)
                  FailureActions(
                    onRetry: ctl.retry,
                    onOffline: networkFailed || !hasKey ? () => openDrillChat(context, ref, replace: true) : null,
                  ),
              ],
            ),
          ),
          if (coach) CoachActionBar(enabled: !state.streaming, onNext: _coachNext),
          if (session.mode == ChatMode.kaiwa)
            KaiwaActionBar(
              enabled: !state.streaming,
              onHint: () => _send(kaiwaHintRequest),
              onFinish: () => _send(kaiwaFinishRequest),
            ),
          ChatInputBar(
            controller: _input,
            streaming: state.streaming,
            onSend: _send,
            onStop: ctl.stop,
            onChanged: () => setState(() {}),
          ),
        ],
      ),
    );
  }

  /// Tin cuối là tin lỗi/dở dang của AI (hoặc ghi chú mất kết nối đứng sau nó) → hiện Thử lại.
  static bool _isFailure(ChatMessageRow last, List<ChatMessageRow> all) {
    var m = last;
    if (m.role == ChatRole.systemNote && all.length > 1) m = all[all.length - 2];
    return m.role == ChatRole.assistant && m.status != ChatStatus.done;
  }
}
