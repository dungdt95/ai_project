import '../core/utils/formatters.dart';
import '../core/utils/json_utils.dart';

/// Một lượt phát biểu trong transcript đa ngôn ngữ của cuộc họp.
class TranscriptSegment {
  const TranscriptSegment({
    required this.id,
    required this.meetingId,
    required this.seq,
    required this.speakerLabel,
    required this.startMs,
    required this.endMs,
    required this.languageCode,
    required this.originalText,
    this.reading,
    required this.viText,
  });

  final String id;
  final String meetingId;
  final int seq;
  final String speakerLabel;
  final int startMs;
  final int endMs;
  final String languageCode;

  /// Nội dung nguyên văn theo ngôn ngữ gốc (`vi`, `ja`, `en`).
  final String originalText;

  /// Phiên âm Furigana (Hiragana) hoặc Romaji cho câu tiếng Nhật (tùy chọn).
  final String? reading;

  /// Bản dịch tiếng Việt (hoặc chính câu tiếng Việt nếu gốc là `vi`).
  final String viText;

  TranscriptSegment copyWith({
    String? id,
    String? meetingId,
    int? seq,
    String? speakerLabel,
    int? startMs,
    int? endMs,
    String? languageCode,
    String? originalText,
    String? reading,
    bool clearReading = false,
    String? viText,
  }) {
    return TranscriptSegment(
      id: id ?? this.id,
      meetingId: meetingId ?? this.meetingId,
      seq: seq ?? this.seq,
      speakerLabel: speakerLabel ?? this.speakerLabel,
      startMs: startMs ?? this.startMs,
      endMs: endMs ?? this.endMs,
      languageCode: languageCode ?? this.languageCode,
      originalText: originalText ?? this.originalText,
      reading: clearReading ? null : (reading ?? this.reading),
      viText: viText ?? this.viText,
    );
  }

  factory TranscriptSegment.fromJson(
    Map<String, dynamic> json, {
    String? fallbackId,
    String? fallbackMeetingId,
    int fallbackSeq = 0,
  }) {
    final hasStartMs = json.containsKey('startMs') || json.containsKey('start_ms');
    final hasEndMs = json.containsKey('endMs') || json.containsKey('end_ms');

    final startMs = hasStartMs
        ? JsonUtils.parseInt(json['startMs'] ?? json['start_ms'])
        : (JsonUtils.parseDouble(json['startSeconds'] ?? json['start_seconds']) *
                1000)
            .round();
    final endMs = hasEndMs
        ? JsonUtils.parseInt(json['endMs'] ?? json['end_ms'])
        : (JsonUtils.parseDouble(json['endSeconds'] ?? json['end_seconds']) *
                1000)
            .round();

    final originalText =
        (json['originalText'] ?? json['original_text'] ?? '').toString().trim();
    final viTextRaw = (json['viText'] ?? json['vi_text'] ?? '').toString().trim();
    final lang = AppFormatters.normalizeLangCode(
      (json['languageCode'] ?? json['language'] ?? json['language_code'])
          ?.toString(),
    );

    return TranscriptSegment(
      id: JsonUtils.nullableString(json['id']) ?? fallbackId ?? '',
      meetingId: JsonUtils.nullableString(
            json['meetingId'] ?? json['meeting_id'],
          ) ??
          fallbackMeetingId ??
          '',
      seq: JsonUtils.parseInt(json['seq'], fallback: fallbackSeq),
      speakerLabel: JsonUtils.nullableString(
            json['speakerLabel'] ?? json['speaker'] ?? json['speaker_label'],
          ) ??
          'Người nói 1',
      startMs: startMs < 0 ? 0 : startMs,
      endMs: endMs < startMs ? startMs : endMs,
      languageCode: lang,
      originalText: originalText,
      reading: JsonUtils.nullableString(json['reading']),
      viText: viTextRaw.isNotEmpty ? viTextRaw : originalText,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'meetingId': meetingId,
        'seq': seq,
        'speakerLabel': speakerLabel,
        'startMs': startMs,
        'endMs': endMs,
        'languageCode': languageCode,
        'originalText': originalText,
        'reading': reading,
        'viText': viText,
      };

  factory TranscriptSegment.fromMap(Map<String, dynamic> map) {
    return TranscriptSegment(
      id: map['id'] as String,
      meetingId: map['meeting_id'] as String,
      seq: JsonUtils.parseInt(map['seq']),
      speakerLabel: map['speaker_label'] as String? ?? 'Người nói 1',
      startMs: JsonUtils.parseInt(map['start_ms']),
      endMs: JsonUtils.parseInt(map['end_ms']),
      languageCode: AppFormatters.normalizeLangCode(
        map['language_code'] as String?,
      ),
      originalText: map['original_text'] as String? ?? '',
      reading: JsonUtils.nullableString(map['reading']),
      viText: map['vi_text'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'meeting_id': meetingId,
        'seq': seq,
        'speaker_label': speakerLabel,
        'start_ms': startMs,
        'end_ms': endMs,
        'language_code': languageCode,
        'original_text': originalText,
        'reading': reading,
        'vi_text': viText,
      };
}
