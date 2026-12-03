import '../core/utils/json_utils.dart';

/// Tin nhắn trong khung Hỏi đáp AI trên ngữ cảnh cuộc họp.
class MeetingChatMessage {
  const MeetingChatMessage({
    required this.id,
    required this.meetingId,
    required this.role,
    required this.content,
    required this.createdAt,
  });

  final String id;
  final String meetingId;

  /// `'user'` hoặc `'assistant'`.
  final String role;
  final String content;
  final DateTime createdAt;

  bool get isUser => role == 'user';

  MeetingChatMessage copyWith({
    String? id,
    String? meetingId,
    String? role,
    String? content,
    DateTime? createdAt,
  }) {
    return MeetingChatMessage(
      id: id ?? this.id,
      meetingId: meetingId ?? this.meetingId,
      role: role ?? this.role,
      content: content ?? this.content,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory MeetingChatMessage.fromJson(Map<String, dynamic> json) {
    final createdRaw = json['createdAt'] ?? json['created_at'];
    DateTime createdAt;
    if (createdRaw is int) {
      createdAt = DateTime.fromMillisecondsSinceEpoch(createdRaw);
    } else if (createdRaw is String) {
      createdAt = DateTime.tryParse(createdRaw) ?? DateTime.now();
    } else {
      createdAt = DateTime.now();
    }

    return MeetingChatMessage(
      id: (json['id'] ?? '').toString(),
      meetingId: (json['meetingId'] ?? json['meeting_id'] ?? '').toString(),
      role: (json['role'] ?? 'user').toString(),
      content: (json['content'] ?? '').toString(),
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'meetingId': meetingId,
        'role': role,
        'content': content,
        'createdAt': createdAt.toIso8601String(),
      };

  factory MeetingChatMessage.fromMap(Map<String, dynamic> map) {
    return MeetingChatMessage(
      id: map['id'] as String,
      meetingId: map['meeting_id'] as String,
      role: map['role'] as String? ?? 'user',
      content: map['content'] as String? ?? '',
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        JsonUtils.parseInt(map['created_at']),
      ),
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'meeting_id': meetingId,
        'role': role,
        'content': content,
        'created_at': createdAt.millisecondsSinceEpoch,
      };
}
