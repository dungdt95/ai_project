import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../core/utils/clock.dart';
import '../models/chat_message.dart';

/// Lưu cuộc trò chuyện của hồ sơ (bảng `chat_messages`).
class ChatRepository {
  ChatRepository({
    required this._db,
    this._clock = const SystemClock(),
    String Function()? newId,
  }) : _newId = newId ?? (() => const Uuid().v4());

  final Database _db;
  final Clock _clock;
  final String Function() _newId;

  /// Toàn bộ tin nhắn, cũ → mới.
  Future<List<ChatMessage>> messages(String itemId) async {
    final rows = await _db.query(
      'chat_messages',
      where: 'item_id = ?',
      whereArgs: [itemId],
      orderBy: 'created_at ASC, rowid ASC',
    );
    return [for (final r in rows) ChatMessage.fromRow(r)];
  }

  /// [limit] tin mới nhất, theo thứ tự cũ → mới.
  Future<List<ChatMessage>> recent(String itemId, {required int limit}) async {
    final rows = await _db.query(
      'chat_messages',
      where: 'item_id = ?',
      whereArgs: [itemId],
      orderBy: 'created_at DESC, rowid DESC',
      limit: limit,
    );
    return [for (final r in rows.reversed) ChatMessage.fromRow(r)];
  }

  Future<ChatMessage> add({
    required String itemId,
    required ChatRole role,
    required String text,
    List<String> photoIds = const [],
  }) async {
    final message = ChatMessage(
      id: _newId(),
      itemId: itemId,
      role: role,
      text: text,
      photoIds: photoIds,
      createdAt: _clock.nowMs(),
    );
    await _db.insert('chat_messages', message.toRow());
    return message;
  }

  /// Xoá toàn bộ cuộc trò chuyện của hồ sơ (ảnh đã đính kèm vẫn ở trong hồ sơ).
  Future<void> clear(String itemId) async {
    await _db.delete(
      'chat_messages',
      where: 'item_id = ?',
      whereArgs: [itemId],
    );
  }
}
