import '../core/utils/json_utils.dart';

/// Mốc đánh dấu quan trọng được người dùng ghi chú trong lúc ghi âm.
class MeetingBookmark {
  const MeetingBookmark({
    required this.id,
    required this.meetingId,
    required this.timestampMs,
    required this.note,
  });

  final String id;
  final String meetingId;
  final int timestampMs;
  final String note;

  MeetingBookmark copyWith({
    String? id,
    String? meetingId,
    int? timestampMs,
    String? note,
  }) {
    return MeetingBookmark(
      id: id ?? this.id,
      meetingId: meetingId ?? this.meetingId,
      timestampMs: timestampMs ?? this.timestampMs,
      note: note ?? this.note,
    );
  }

  factory MeetingBookmark.fromJson(Map<String, dynamic> json) {
    return MeetingBookmark(
      id: (json['id'] ?? '').toString(),
      meetingId: (json['meetingId'] ?? json['meeting_id'] ?? '').toString(),
      timestampMs: JsonUtils.parseInt(
        json['timestampMs'] ?? json['timestamp_ms'],
      ),
      note: (json['note'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'meetingId': meetingId,
        'timestampMs': timestampMs,
        'note': note,
      };

  factory MeetingBookmark.fromMap(Map<String, dynamic> map) {
    return MeetingBookmark(
      id: map['id'] as String,
      meetingId: map['meeting_id'] as String,
      timestampMs: JsonUtils.parseInt(map['timestamp_ms']),
      note: map['note'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'meeting_id': meetingId,
        'timestamp_ms': timestampMs,
        'note': note,
      };
}
