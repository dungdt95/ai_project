import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jpack_core/jpack_core.dart' show stableSeed;

import '../data/chat/api_key_store.dart';
import '../data/chat/chat_context_loader.dart';
import '../data/chat/chat_llm_client.dart';
import '../data/chat/chat_repository.dart';
import '../data/chat/gemini_client.dart';
import '../data/chat/offline_drill_loader.dart';
import '../data/progress_db/progress_database.dart';
import 'providers.dart';
import 'study_providers.dart';

// Provider của M12: chat ôn tập (AI Sensei + Bot đố offline).

/// Kho API key. Bản thật dùng Android Keystore; test override bằng `MemoryApiKeyStore`.
final apiKeyStoreProvider = Provider<ApiKeyStore>((ref) => SecureApiKeyStore());

/// Dạng che của API key (`••••abcd`), `null` = chưa có key. Key đầy đủ KHÔNG nằm trong state.
class ApiKeyController extends AsyncNotifier<String?> {
  @override
  Future<String?> build() async {
    final k = await ref.read(apiKeyStoreProvider).read();
    return k == null ? null : maskApiKey(k);
  }

  Future<void> save(String key) async {
    final k = key.trim();
    if (k.isEmpty) return;
    await ref.read(apiKeyStoreProvider).write(k);
    state = AsyncData(maskApiKey(k));
  }

  Future<void> clear() async {
    await ref.read(apiKeyStoreProvider).delete();
    state = const AsyncData(null);
  }
}

final apiKeyProvider = AsyncNotifierProvider<ApiKeyController, String?>(ApiKeyController.new);

/// Đã có API key (chưa biết thì coi như chưa).
final hasApiKeyProvider = Provider<bool>((ref) => ref.watch(apiKeyProvider).asData?.value != null);

/// Cổng gọi LLM; test override bằng bản giả (không bao giờ gọi mạng thật trong test).
final chatLlmClientProvider = Provider<ChatLlmClient>(
  (ref) => GeminiClient(client: ref.watch(httpClientProvider), keyStore: ref.watch(apiKeyStoreProvider)),
);

final chatRepositoryProvider = Provider<ChatRepository>(
  (ref) => ChatRepository(progress: ref.watch(progressDbProvider), clock: ref.watch(appEnvProvider).clock),
);

final chatSessionsProvider = StreamProvider<List<ChatSessionRow>>(
  (ref) => ref.watch(chatRepositoryProvider).watchSessions(),
);

final chatSessionProvider = FutureProvider.autoDispose.family<ChatSessionRow?, int>(
  (ref, id) => ref.watch(chatRepositoryProvider).session(id),
);

final chatMessagesProvider = StreamProvider.autoDispose.family<List<ChatMessageRow>, int>(
  (ref, id) => ref.watch(chatRepositoryProvider).watchMessages(id),
);

final chatContextLoaderProvider = Provider<ChatContextLoader>(
  (ref) => ChatContextLoader(
    content: ref.watch(contentRepositoryProvider),
    progress: ref.watch(progressDbProvider),
    mistakes: ref.watch(mistakeRepositoryProvider),
    resolver: ref.watch(mistakeResolverProvider),
  ),
);

/// Lần gọi AI gần nhất (trong lần chạy app này) bị lỗi mạng/máy chủ: dùng để đề xuất Bot đố offline (M12.8).
class ChatNetworkFailed extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool v) => state = v;
}

final chatNetworkFailedProvider = NotifierProvider<ChatNetworkFailed, bool>(ChatNetworkFailed.new);

/// Bộ đố của Bot offline. Đáp án nhiễu chọn tất định theo ngày (DEV_RULES §8.6); test override bằng `Random(seed)`.
final offlineDrillLoaderProvider = Provider<OfflineDrillLoader>((ref) {
  final day = ref.watch(appEnvProvider).clock.now().toUtc().toIso8601String().substring(0, 10);
  return OfflineDrillLoader(
    content: ref.watch(contentRepositoryProvider),
    progress: ref.watch(progressDbProvider),
    mistakes: ref.watch(mistakeRepositoryProvider),
    resolver: ref.watch(mistakeResolverProvider),
    random: Random(stableSeed('offline_drill:$day')),
  );
});
