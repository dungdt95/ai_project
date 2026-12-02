import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/m12_providers.dart';
import '../../app/providers.dart';
import 'chat_errors.dart';
import 'chat_models.dart';
import 'chat_repository.dart';
import 'chat_turns.dart';
import 'kaiwa_scenarios.dart';
import 'prompts.dart';

/// Trạng thái tức thời của một phiên chat AI. Tin đã chốt nằm trong DB; ở đây chỉ có phần đang stream.
class ChatState {
  const ChatState({this.streaming = false, this.streamingText = '', this.lastError});

  final bool streaming;

  /// Phần chữ đã nhận của tin trả lời đang stream (CHƯA ghi DB — chỉ ghi khi kết thúc/dừng/lỗi).
  final String streamingText;

  /// Mã lỗi của lần gọi gần nhất trong phiên này (null nếu lần gần nhất ổn).
  final ChatErrorCode? lastError;
}

const _newFreeTitle = 'Hỏi tự do';

/// Điều khiển một phiên chat AI: gửi tin, stream trả lời, dừng, thử lại. Không bao giờ ghi `srs_cards`.
class ChatSessionController extends Notifier<ChatState> {
  ChatSessionController(this.sessionId);

  final int sessionId;

  late final ChatRepository _repo = ref.read(chatRepositoryProvider);
  StreamSubscription<ChatDelta>? _sub;
  Completer<void>? _done;
  final _buf = StringBuffer();
  bool _stopped = false;

  @override
  ChatState build() {
    ref.onDispose(() {
      // Rời màn khi đang stream: huỷ request và giữ phần đã nhận (không mất chữ).
      final sub = _sub;
      _sub = null;
      sub?.cancel();
      if (_buf.isNotEmpty) {
        _repo
            .addMessage(sessionId, role: ChatRole.assistant, content: _buf.toString(), status: ChatStatus.partial)
            .ignore();
      }
      _buf.clear();
    });
    return const ChatState();
  }

  /// Gửi một tin của người dùng rồi chờ trả lời xong (hoặc dừng/lỗi).
  Future<void> send(String text) async {
    final t = text.trim();
    if (t.isEmpty || state.streaming) return;
    final session = await _repo.session(sessionId);
    if (session == null) return;
    await _repo.addMessage(sessionId, role: ChatRole.user, content: t, status: ChatStatus.done);
    if (session.title == _newFreeTitle && session.mode == ChatMode.free) {
      await _repo.renameSession(sessionId, t.length > 40 ? '${t.substring(0, 40)}…' : t);
      ref.invalidate(chatSessionProvider(sessionId));
    }
    await _run();
  }

  /// Thử lại sau lỗi/ngắt: bỏ tin trả lời lỗi/dở dang cuối cùng rồi gửi lại cùng lịch sử.
  Future<void> retry() async {
    if (state.streaming) return;
    final msgs = await _repo.messages(sessionId);
    if (msgs.isEmpty) return;
    final last = msgs.last;
    if (last.role == ChatRole.systemNote && msgs.length > 1) {
      // Bỏ ghi chú "mất kết nối" của lần lỗi trước rồi xét tin trước đó.
      await _repo.deleteMessage(last.id);
      return retry();
    }
    if (last.role == ChatRole.assistant && last.status != ChatStatus.done) await _repo.deleteMessage(last.id);
    await _run();
  }

  /// Dừng khi đang stream: huỷ request, giữ phần đã nhận (status partial).
  Future<void> stop() async {
    if (!state.streaming) return;
    _stopped = true;
    await _sub?.cancel();
    _sub = null;
    final d = _done;
    if (d != null && !d.isCompleted) d.complete();
  }

  Future<void> _run() async {
    final session = await _repo.session(sessionId);
    if (session == null) return;
    final settings = ref.read(settingsProvider);
    final turns = buildChatTurns(await _repo.messages(sessionId));
    if (turns.isEmpty || !turns.last.isUser) return;

    final client = ref.read(chatLlmClientProvider);
    final network = ref.read(chatNetworkFailedProvider.notifier);
    var prompt = '';
    try {
      prompt = await ref
          .read(chatContextLoaderProvider)
          .systemPrompt(mode: session.mode, contextUid: session.contextUid, sendContext: settings.chatSendContext);
    } on Object {
      // Không dựng được ngữ cảnh (DB lỗi...): vẫn hỏi được, chỉ thiếu ngữ cảnh.
      prompt = buildSystemPrompt(
        mode: session.mode,
        level: 'N5',
        contextJson: '{}',
        scenario: kaiwaScenarioFor(session.contextUid),
      );
    }

    _buf.clear();
    _stopped = false;
    _done = Completer<void>();
    state = const ChatState(streaming: true);
    ChatDelta? terminal;
    String? fallback;
    _sub = client
        .stream(
          ChatRequest(
            model: settings.chatModel,
            systemPrompt: prompt,
            turns: turns,
            maxOutputTokens: settings.chatMaxOutputTokens,
          ),
        )
        .listen(
          (d) {
            switch (d) {
              case ChatText():
                _buf.write(d.text);
                state = ChatState(streaming: true, streamingText: _buf.toString());
              case ChatFallback():
                fallback = d.model;
              case ChatFinish() || ChatBlocked() || ChatError():
                terminal = d;
            }
          },
          onError: (Object _) => terminal = const ChatError(ChatErrorCode.other),
          onDone: () {
            if (!_done!.isCompleted) _done!.complete();
          },
        );
    await _done!.future;
    _sub = null;

    final text = _buf.toString();
    _buf.clear();
    final usedFallback = fallback;
    if (usedFallback != null) {
      await _repo.addMessage(
        sessionId,
        role: ChatRole.systemNote,
        content: chatFallbackNote(settings.chatModel, usedFallback),
      );
    }
    ChatErrorCode? error;
    final t = terminal;
    if (_stopped) {
      if (text.isNotEmpty) await _add(text, ChatStatus.partial);
    } else if (t is ChatFinish) {
      final truncated = t.reason == 'MAX_TOKENS';
      if (text.trim().isEmpty) {
        error = ChatErrorCode.badResponse;
        await _add(chatErrorMessage(error, model: settings.chatModel), ChatStatus.error);
      } else {
        // Bị cắt do giới hạn độ dài: giữ phần đã nhận ở trạng thái partial (có "Thử lại") và báo rõ.
        await _add(text, truncated ? ChatStatus.partial : ChatStatus.done);
      }
      if (truncated) {
        await _repo.addMessage(sessionId, role: ChatRole.systemNote, content: chatTruncatedNote);
      }
    } else if (t is ChatBlocked) {
      if (text.isNotEmpty) await _add(text, ChatStatus.partial);
      await _add(chatBlockedMessage, ChatStatus.error);
    } else {
      final e = t is ChatError ? t : const ChatError(ChatErrorCode.network, detail: 'stream_closed');
      error = e.code;
      if (text.isNotEmpty) {
        await _add(text, ChatStatus.partial);
      } else {
        await _add(chatErrorText(e, model: settings.chatModel), ChatStatus.error);
      }
      if (suggestsOffline(error) && error != ChatErrorCode.noKey) {
        await _repo.addMessage(
          sessionId,
          role: ChatRole.systemNote,
          content: 'Mất kết nối tới Sensei. Bạn có thể chuyển sang Bot đố offline để tiếp tục ôn.',
        );
      }
    }
    network.set(error != null && suggestsOffline(error));
    state = ChatState(lastError: error);
  }

  Future<void> _add(String content, String status) =>
      _repo.addMessage(sessionId, role: ChatRole.assistant, content: content, status: status);
}

final chatControllerProvider = NotifierProvider.autoDispose.family<ChatSessionController, ChatState, int>(
  ChatSessionController.new,
);
