import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/gemini_client.dart';
import '../../core/image/image_picker_service.dart';
import '../../data/chat_service.dart';
import '../../data/providers.dart';
import '../../models/chat_message.dart';
import '../home/home_providers.dart';
import '../item/item_providers.dart';

class ChatState {
  const ChatState({
    this.messages = const [],
    this.photoFiles = const {},
    this.drafts = const [],
    this.sending = false,
    this.error,
  });

  final List<ChatMessage> messages;

  /// photoId → tên file (để hiện ảnh đã đính kèm).
  final Map<String, String> photoFiles;

  /// Ảnh gốc đang chờ gửi kèm tin tiếp theo (tối đa [ChatService.maxPhotosPerMessage]).
  final List<Uint8List> drafts;
  final bool sending;

  /// Lỗi lần trả lời gần nhất; còn tin người dùng chưa được trả lời → "Gửi lại".
  final String? error;

  /// Tin cuối là của người dùng, chưa có câu trả lời.
  bool get hasUnanswered =>
      messages.isNotEmpty && messages.last.role == ChatRole.user;

  ChatState copyWith({
    List<ChatMessage>? messages,
    Map<String, String>? photoFiles,
    List<Uint8List>? drafts,
    bool? sending,
    Object? error = _keep,
  }) => ChatState(
    messages: messages ?? this.messages,
    photoFiles: photoFiles ?? this.photoFiles,
    drafts: drafts ?? this.drafts,
    sending: sending ?? this.sending,
    error: identical(error, _keep) ? this.error : error as String?,
  );

  static const Object _keep = Object();
}

/// Hỏi đáp của một hồ sơ: gửi, trả lời, lỗi + gửi lại, huỷ, xoá cuộc trò chuyện.
class ChatController extends AsyncNotifier<ChatState> {
  ChatController(this.itemId);

  final String itemId;
  CancelToken? _token;

  @override
  Future<ChatState> build() async {
    ref.onDispose(() => _token?.cancel());
    return _load(const ChatState());
  }

  Future<ChatState> _load(ChatState base) async {
    final messages = await ref.read(chatServiceProvider).messages(itemId);
    final files = await _photoFiles(messages);
    return base.copyWith(messages: messages, photoFiles: files);
  }

  /// Tải lại tin nhắn nhưng không bao giờ ném lỗi (giữ nguyên trạng thái cũ).
  Future<ChatState> _reload(ChatState base) async {
    try {
      return await _load(base);
    } on Object catch (e) {
      debugPrint('Không tải lại được tin nhắn: ${e.runtimeType}');
      return base;
    }
  }

  Future<Map<String, String>> _photoFiles(List<ChatMessage> messages) async {
    if (messages.every((m) => m.photoIds.isEmpty)) return const {};
    final all = await ref.read(itemRepositoryProvider).photosOfItem(itemId);
    return {for (final p in all) p.id: p.fileName};
  }

  ChatState? get _current => state.value;

  void _set(ChatState next) {
    if (ref.mounted) state = AsyncData(next);
  }

  /// Chọn ảnh để đính kèm; trả thông báo lỗi tiếng Việt hoặc null.
  Future<String?> addDraftPhoto(PickSource source) async {
    final cur = _current;
    if (cur == null) return null;
    if (cur.drafts.length >= ChatService.maxPhotosPerMessage) {
      return 'Mỗi tin chỉ đính kèm tối đa 2 ảnh.';
    }
    try {
      final raw = await ref.read(imagePickerServiceProvider).pick(source);
      final latest = _current;
      if (raw == null || latest == null || !ref.mounted) return null;
      _set(latest.copyWith(drafts: [...latest.drafts, raw]));
      return null;
    } on Object catch (e) {
      debugPrint('Lỗi chọn ảnh hỏi đáp: ${e.runtimeType}');
      return 'Không mở được camera hoặc thư viện ảnh. Hãy kiểm tra quyền truy cập.';
    }
  }

  void removeDraft(int index) {
    final cur = _current;
    if (cur == null || index < 0 || index >= cur.drafts.length) return;
    _set(cur.copyWith(drafts: [...cur.drafts]..removeAt(index)));
  }

  /// Lưu tin người dùng rồi gọi AI. Tin vẫn còn nếu AI lỗi (có "Gửi lại").
  Future<void> send(String text) async {
    final cur = _current;
    if (cur == null || cur.sending) return;
    final service = ref.read(chatServiceProvider);
    // Token tạo ngay từ lúc bấm gửi: Huỷ trong lúc còn đang lưu tin/ảnh vẫn có tác dụng.
    _token = CancelToken();
    _set(cur.copyWith(sending: true, error: null));
    try {
      await service.addUserMessage(itemId, text, rawPhotos: cur.drafts);
    } on AiException catch (e) {
      final latest = _current;
      if (latest != null) {
        _set(latest.copyWith(sending: false, error: e.message));
      }
      return;
    }
    if (!ref.mounted) return;
    if (cur.drafts.isNotEmpty) {
      ref.invalidate(itemDetailProvider(itemId));
      ref.invalidate(itemListProvider);
    }
    final loaded = await _reload(
      (_current ?? cur).copyWith(drafts: const [], sending: true),
    );
    _set(loaded);
    await _reply();
  }

  /// "Gửi lại": trả lời lại tin người dùng đang chờ, không tạo tin trùng.
  Future<void> retry() async {
    final cur = _current;
    if (cur == null || cur.sending || !cur.hasUnanswered) return;
    _token = CancelToken();
    _set(cur.copyWith(sending: true, error: null));
    await _reply();
  }

  Future<void> _reply() async {
    final token = _token ?? (_token = CancelToken());
    String? error;
    try {
      if (token.isCancelled) throw const AiCancelledException();
      await ref.read(chatServiceProvider).reply(itemId, cancelToken: token);
    } on AiCancelledException {
      error = 'Đã huỷ. Bấm "Gửi lại" để hỏi AI lần nữa.';
    } on AiException catch (e) {
      error = e.message;
    } on Object catch (e) {
      debugPrint('Lỗi hỏi đáp: ${e.runtimeType}');
      error = 'Đã xảy ra lỗi khi hỏi đáp. Hãy thử lại.';
    }
    if (!ref.mounted) return;
    final loaded = await _reload(_current ?? const ChatState());
    _set(loaded.copyWith(sending: false, error: error));
  }

  void cancel() => _token?.cancel();

  Future<void> clear() async {
    final cur = _current;
    if (cur == null || cur.sending) return;
    await ref.read(chatServiceProvider).clear(itemId);
    if (!ref.mounted) return;
    _set(cur.copyWith(messages: const [], error: null));
  }
}

final chatControllerProvider = AsyncNotifierProvider.autoDispose
    .family<ChatController, ChatState, String>(
      ChatController.new,
      retry: noAutoRetry,
    );
