import 'package:drift/drift.dart';

import '../../core/clock.dart';
import '../progress_db/progress_database.dart';

/// Phiên và tin nhắn chat trong `progress.db` (có trong sao lưu). Không đụng `srs_cards` (DEV_RULES §9.4).
class ChatRepository {
  ChatRepository({required this.progress, required this.clock});

  final ProgressDatabase progress;
  final Clock clock;

  /// Tạo phiên mới; trả id.
  Future<int> createSession({required String mode, required String title, String? contextUid}) {
    final now = clock.nowMs();
    return progress
        .into(progress.chatSessions)
        .insert(
          ChatSessionsCompanion.insert(
            mode: mode,
            contextUid: Value(contextUid),
            title: title,
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Stream<List<ChatSessionRow>> watchSessions() => (progress.select(
    progress.chatSessions,
  )..orderBy([(t) => OrderingTerm.desc(t.updatedAt), (t) => OrderingTerm.desc(t.id)])).watch();

  Future<ChatSessionRow?> session(int id) =>
      (progress.select(progress.chatSessions)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<void> renameSession(int id, String title) {
    final t = title.trim();
    if (t.isEmpty) return Future.value();
    return (progress.update(
      progress.chatSessions,
    )..where((s) => s.id.equals(id))).write(ChatSessionsCompanion(title: Value(t)));
  }

  /// Đổi mục gắn với phiên (Sentence Coach: "Mục tiếp theo") kèm tiêu đề mới.
  Future<void> setContext(int id, {required String contextUid, required String title}) => (progress.update(
    progress.chatSessions,
  )..where((s) => s.id.equals(id))).write(ChatSessionsCompanion(contextUid: Value(contextUid), title: Value(title)));

  /// Xoá phiên và toàn bộ tin nhắn của nó trong cùng một transaction.
  Future<void> deleteSession(int id) => progress.transaction(() async {
    await (progress.delete(progress.chatMessages)..where((m) => m.sessionId.equals(id))).go();
    await (progress.delete(progress.chatSessions)..where((s) => s.id.equals(id))).go();
  });

  /// Xoá toàn bộ lịch sử chat (Cài đặt).
  Future<void> deleteAll() => progress.transaction(() async {
    await progress.delete(progress.chatMessages).go();
    await progress.delete(progress.chatSessions).go();
  });

  /// Thêm tin nhắn và cập nhật `updated_at` của phiên. Trả id tin nhắn.
  Future<int> addMessage(int sessionId, {required String role, required String content, String? status}) =>
      progress.transaction(() async {
        final now = clock.nowMs();
        final id = await progress
            .into(progress.chatMessages)
            .insert(
              ChatMessagesCompanion.insert(
                sessionId: sessionId,
                role: role,
                content: content,
                createdAt: now,
                status: status == null ? const Value.absent() : Value(status),
              ),
            );
        await (progress.update(
          progress.chatSessions,
        )..where((s) => s.id.equals(sessionId))).write(ChatSessionsCompanion(updatedAt: Value(now)));
        return id;
      });

  Future<void> deleteMessage(int id) => (progress.delete(progress.chatMessages)..where((m) => m.id.equals(id))).go();

  /// Tin nhắn của phiên theo thứ tự thời gian (id tăng dần).
  Future<List<ChatMessageRow>> messages(int sessionId) =>
      (progress.select(progress.chatMessages)
            ..where((m) => m.sessionId.equals(sessionId))
            ..orderBy([(m) => OrderingTerm.asc(m.id)]))
          .get();

  Stream<List<ChatMessageRow>> watchMessages(int sessionId) =>
      (progress.select(progress.chatMessages)
            ..where((m) => m.sessionId.equals(sessionId))
            ..orderBy([(m) => OrderingTerm.asc(m.id)]))
          .watch();
}
