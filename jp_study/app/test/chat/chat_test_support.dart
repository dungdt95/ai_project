import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jpstudy/app/m12_providers.dart';
import 'package:jpstudy/app/providers.dart';
import 'package:jpstudy/data/chat/api_key_store.dart';
import 'package:jpstudy/data/chat/chat_llm_client.dart';
import 'package:jpstudy/data/chat/chat_models.dart';

import '../learn/learn_test_support.dart';
import '../support/pack_fixtures.dart';

/// Bản giả của [ChatLlmClient]: ghi lại yêu cầu, trả luồng theo kịch bản (KHÔNG bao giờ gọi mạng).
class FakeLlm implements ChatLlmClient {
  final requests = <ChatRequest>[];

  /// Kịch bản cho các lần gọi kế tiếp (lần nào hết kịch bản thì trả lỗi `other`).
  final _scripts = <Stream<ChatDelta> Function()>[];

  void enqueue(List<ChatDelta> deltas) => _scripts.add(() => Stream.fromIterable(deltas));

  /// Luồng điều khiển tay (để test Dừng/đang stream).
  StreamController<ChatDelta> enqueueLive() {
    final c = StreamController<ChatDelta>();
    _scripts.add(() => c.stream);
    return c;
  }

  @override
  Stream<ChatDelta> stream(ChatRequest request) {
    requests.add(request);
    if (_scripts.isEmpty) return Stream.value(const ChatError(ChatErrorCode.other));
    return _scripts.removeAt(0)();
  }
}

/// Dựng container Riverpod có DB in-memory + client giả. Gọi `dispose()` ở tearDown.
class ChatTestEnv {
  ChatTestEnv._(this.env, this.llm, this.keys, this.container);

  final TestEnv env;
  final FakeLlm llm;
  final MemoryApiKeyStore keys;
  final ProviderContainer container;

  static ChatTestEnv create({String? apiKey = 'AIzaSyFAKE-test-key-0000'}) {
    final env = TestEnv.create();
    final llm = FakeLlm();
    final keys = MemoryApiKeyStore(apiKey);
    final container = ProviderContainer(
      overrides: [
        appEnvProvider.overrideWithValue(appEnvFor(env)),
        chatLlmClientProvider.overrideWithValue(llm),
        apiKeyStoreProvider.overrideWithValue(keys),
      ],
    );
    return ChatTestEnv._(env, llm, keys, container);
  }

  Future<void> dispose() async {
    container.dispose();
    await env.dispose();
  }
}
