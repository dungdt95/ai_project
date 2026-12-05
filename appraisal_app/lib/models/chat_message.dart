import 'dart:convert';

import 'item.dart' show decodeJsonColumn;
import 'json_reader.dart';

enum ChatRole {
  user,
  model;

  static ChatRole parse(String name) {
    for (final r in values) {
      if (r.name == name) return r;
    }
    throw DataFormatException('Vai trò tin nhắn "$name" không hợp lệ.');
  }
}

/// Thông báo thay cho câu trả lời dính cụm từ cấm (PLAN §4.9).
const String hiddenChatNotice =
    'Nội dung này đã bị ẩn vì lý do an toàn. Hãy hỏi bác sĩ thú y/chuyên gia.';

/// Một tin nhắn hỏi đáp của hồ sơ (bảng `chat_messages`).
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.itemId,
    required this.role,
    required this.text,
    this.photoIds = const [],
    required this.createdAt,
  });

  factory ChatMessage.fromJson(Object? raw) {
    final r = JsonReader.of(raw, 'tin nhắn');
    return ChatMessage(
      id: r.nonEmptyString('id'),
      itemId: r.nonEmptyString('item_id'),
      role: ChatRole.parse(r.string('role')),
      text: r.string('text'),
      photoIds: r.stringList('photo_ids'),
      createdAt: r.integer('created_at'),
    );
  }

  factory ChatMessage.fromRow(Map<String, Object?> row) {
    return ChatMessage.fromJson({
      ...row,
      'photo_ids': decodeJsonColumn(row['photo_ids'], 'photo_ids'),
    });
  }

  final String id;
  final String itemId;
  final ChatRole role;
  final String text;

  /// Id ảnh (bảng `check_photos`) đính kèm.
  final List<String> photoIds;
  final int createdAt;

  bool get isHidden => role == ChatRole.model && text == hiddenChatNotice;

  Map<String, Object?> toRow() => {
    'id': id,
    'item_id': itemId,
    'role': role.name,
    'text': text,
    'photo_ids': jsonEncode(photoIds),
    'created_at': createdAt,
  };
}
