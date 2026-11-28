import 'chat_context_ref.dart';
import 'chat_models.dart';
import 'chat_repository.dart';
import 'kaiwa_scenarios.dart';

/// Tạo phiên Kaiwa: ghi chú tình huống (system_note) rồi câu mở đầu của bot như một tin assistant cục bộ.
/// Câu mở đầu KHÔNG được gửi trong `contents` (Gemini cần lượt đầu là `user` — `buildChatTurns` bỏ lượt model đứng đầu);
/// bot biết nó nhờ system prompt (`buildSystemPrompt` đưa câu mở đầu vào phần Kaiwa).
Future<int> createKaiwaSession(ChatRepository repo, KaiwaScenario s) async {
  final id = await repo.createSession(
    mode: ChatMode.kaiwa,
    title: s.titleVi,
    contextUid: ChatContextRef.kaiwa(s.id).encode(),
  );
  await repo.addMessage(
    id,
    role: ChatRole.systemNote,
    content:
        'Tình huống (${s.level}): ${s.titleVi}. Bạn nói chuyện với ${s.botRoleVi} — ${s.botName}.\nMục tiêu: ${s.goalVi}',
  );
  await repo.addMessage(id, role: ChatRole.assistant, content: s.opening);
  return id;
}
