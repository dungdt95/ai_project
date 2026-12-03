import 'package:uuid/uuid.dart';

import '../core/utils/formatters.dart';
import '../core/utils/json_utils.dart';
import 'action_item.dart';
import 'meeting_summary.dart';
import 'transcript_segment.dart';

/// Kết quả phân tích cuộc họp hoàn chỉnh trả về từ Gemini 2.5 Flash.
class MeetingAnalysisResult {
  const MeetingAnalysisResult({
    required this.suggestedTitle,
    required this.detectedLanguages,
    required this.summary,
    required this.segments,
    required this.actionItems,
  });

  final String suggestedTitle;
  final List<String> detectedLanguages;
  final MeetingSummary summary;
  final List<TranscriptSegment> segments;
  final List<ActionItem> actionItems;

  static const _uuid = Uuid();

  /// Parse JSON từ Gemini (an toàn trước markdown fences, field thiếu hoặc null).
  factory MeetingAnalysisResult.parseGeminiJson(
    String rawText, {
    required String meetingId,
    String fallbackTitle = 'Biên bản cuộc họp',
    bool preserveExistingSegments = false,
  }) {
    final json = JsonUtils.decodeJsonObject(rawText);

    final suggestedTitle =
        JsonUtils.nullableString(json['suggestedTitle']) ?? fallbackTitle;

    final rawSummaryMap = json['summaryVi'] ?? json['summary'];
    final summaryMap = rawSummaryMap is Map
        ? Map<String, dynamic>.from(rawSummaryMap)
        : <String, dynamic>{};

    final parsedSummary = MeetingSummary.fromJson(
      summaryMap,
      fallbackMeetingId: meetingId,
    );

    // Tạo lại ID chuẩn cho action items để lưu SQLite không bị trùng khóa.
    final actionItems = parsedSummary.actionItems
        .map(
          (item) => item.copyWith(
            id: _uuid.v4(),
            meetingId: meetingId,
          ),
        )
        .toList();

    final segments = <TranscriptSegment>[];
    if (!preserveExistingSegments && json['segments'] is List) {
      final rawSegments = json['segments'] as List;
      for (var i = 0; i < rawSegments.length; i++) {
        final item = rawSegments[i];
        if (item is Map) {
          final seg = TranscriptSegment.fromJson(
            Map<String, dynamic>.from(item),
            fallbackId: _uuid.v4(),
            fallbackMeetingId: meetingId,
            fallbackSeq: i,
          );
          if (seg.originalText.isNotEmpty || seg.viText.isNotEmpty) {
            segments.add(seg);
          }
        }
      }
    }

    var detectedLanguages = JsonUtils.stringList(
      json['detectedLanguages'] ?? json['detected_languages'],
    ).map(AppFormatters.normalizeLangCode).toSet().toList();

    if (detectedLanguages.isEmpty && segments.isNotEmpty) {
      detectedLanguages =
          segments.map((s) => s.languageCode).toSet().toList();
    }
    if (detectedLanguages.isEmpty) {
      detectedLanguages = ['vi'];
    }

    return MeetingAnalysisResult(
      suggestedTitle: suggestedTitle,
      detectedLanguages: detectedLanguages,
      summary: parsedSummary.copyWith(actionItems: actionItems),
      segments: segments,
      actionItems: actionItems,
    );
  }
}
