import '../core/utils/json_utils.dart';
import 'action_item.dart';

/// Tóm tắt chuẩn bằng tiếng Việt của cuộc họp đa ngôn ngữ.
class MeetingSummary {
  const MeetingSummary({
    required this.overview,
    this.keyPoints = const [],
    this.decisions = const [],
    this.openQuestions = const [],
    this.actionItems = const [],
  });

  static const empty = MeetingSummary(overview: '');

  final String overview;
  final List<String> keyPoints;
  final List<String> decisions;
  final List<String> openQuestions;
  final List<ActionItem> actionItems;

  bool get isEmpty =>
      overview.trim().isEmpty &&
      keyPoints.isEmpty &&
      decisions.isEmpty &&
      openQuestions.isEmpty &&
      actionItems.isEmpty;

  MeetingSummary copyWith({
    String? overview,
    List<String>? keyPoints,
    List<String>? decisions,
    List<String>? openQuestions,
    List<ActionItem>? actionItems,
  }) {
    return MeetingSummary(
      overview: overview ?? this.overview,
      keyPoints: keyPoints ?? this.keyPoints,
      decisions: decisions ?? this.decisions,
      openQuestions: openQuestions ?? this.openQuestions,
      actionItems: actionItems ?? this.actionItems,
    );
  }

  factory MeetingSummary.fromJson(
    Map<String, dynamic> json, {
    String? fallbackMeetingId,
  }) {
    final rawActionItems = json['actionItems'] ?? json['action_items'];
    final parsedItems = <ActionItem>[];
    if (rawActionItems is List) {
      for (var i = 0; i < rawActionItems.length; i++) {
        final item = rawActionItems[i];
        if (item is Map) {
          final parsed = ActionItem.fromJson(
            Map<String, dynamic>.from(item),
            fallbackId: 'ai_${fallbackMeetingId ?? 'tmp'}_$i',
            fallbackMeetingId: fallbackMeetingId,
          );
          if (parsed.task.isNotEmpty) {
            parsedItems.add(parsed);
          }
        }
      }
    }

    return MeetingSummary(
      overview: (json['overview'] ?? '').toString().trim(),
      keyPoints: JsonUtils.stringList(json['keyPoints'] ?? json['key_points']),
      decisions: JsonUtils.stringList(json['decisions']),
      openQuestions: JsonUtils.stringList(
        json['openQuestions'] ?? json['open_questions'],
      ),
      actionItems: parsedItems,
    );
  }

  Map<String, dynamic> toJson() => {
        'overview': overview,
        'keyPoints': keyPoints,
        'decisions': decisions,
        'openQuestions': openQuestions,
        'actionItems': actionItems.map((e) => e.toJson()).toList(),
      };
}
