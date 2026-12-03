import '../core/utils/json_utils.dart';

/// Một đầu việc cần thực hiện (Action Item) rút trích từ cuộc họp.
class ActionItem {
  const ActionItem({
    required this.id,
    required this.meetingId,
    required this.assignee,
    required this.task,
    this.dueDate,
    this.isCompleted = false,
    this.reminderAt,
  });

  final String id;
  final String meetingId;
  final String assignee;
  final String task;
  final String? dueDate;
  final bool isCompleted;
  final DateTime? reminderAt;

  ActionItem copyWith({
    String? id,
    String? meetingId,
    String? assignee,
    String? task,
    String? dueDate,
    bool clearDueDate = false,
    bool? isCompleted,
    DateTime? reminderAt,
    bool clearReminderAt = false,
  }) {
    return ActionItem(
      id: id ?? this.id,
      meetingId: meetingId ?? this.meetingId,
      assignee: assignee ?? this.assignee,
      task: task ?? this.task,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      isCompleted: isCompleted ?? this.isCompleted,
      reminderAt: clearReminderAt ? null : (reminderAt ?? this.reminderAt),
    );
  }

  static DateTime? _parseReminder(dynamic raw) {
    if (raw == null) return null;
    if (raw is int) {
      return raw > 0 ? DateTime.fromMillisecondsSinceEpoch(raw) : null;
    }
    if (raw is num) {
      final ms = raw.toInt();
      return ms > 0 ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
    }
    if (raw is String && raw.trim().isNotEmpty) {
      final asInt = int.tryParse(raw.trim());
      if (asInt != null && asInt > 0) {
        return DateTime.fromMillisecondsSinceEpoch(asInt);
      }
      return DateTime.tryParse(raw.trim());
    }
    return null;
  }

  factory ActionItem.fromJson(
    Map<String, dynamic> json, {
    String? fallbackId,
    String? fallbackMeetingId,
  }) {
    return ActionItem(
      id: JsonUtils.nullableString(json['id']) ?? fallbackId ?? '',
      meetingId: JsonUtils.nullableString(
            json['meetingId'] ?? json['meeting_id'],
          ) ??
          fallbackMeetingId ??
          '',
      assignee: JsonUtils.nullableString(json['assignee']) ?? 'Chưa phân công',
      task: (json['task'] ?? '').toString().trim(),
      dueDate: JsonUtils.nullableString(json['dueDate'] ?? json['due_date']),
      isCompleted: JsonUtils.parseBool(
        json['isCompleted'] ?? json['is_completed'],
      ),
      reminderAt: _parseReminder(json['reminderAt'] ?? json['reminder_at']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'meetingId': meetingId,
        'assignee': assignee,
        'task': task,
        'dueDate': dueDate,
        'isCompleted': isCompleted,
        'reminderAt': reminderAt?.toIso8601String(),
      };

  factory ActionItem.fromMap(Map<String, dynamic> map) {
    return ActionItem(
      id: map['id'] as String,
      meetingId: map['meeting_id'] as String,
      assignee: map['assignee'] as String? ?? 'Chưa phân công',
      task: map['task'] as String? ?? '',
      dueDate: JsonUtils.nullableString(map['due_date']),
      isCompleted: JsonUtils.parseBool(map['is_completed']),
      reminderAt: _parseReminder(map['reminder_at']),
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'meeting_id': meetingId,
        'assignee': assignee,
        'task': task,
        'due_date': dueDate,
        'is_completed': isCompleted ? 1 : 0,
        'reminder_at': reminderAt?.millisecondsSinceEpoch,
      };
}
