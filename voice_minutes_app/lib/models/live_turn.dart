import '../core/utils/formatters.dart';
import '../core/utils/json_utils.dart';

/// Một lượt thoại trong phiên Nghe dịch Hội thoại trực tiếp hoặc Live Subtitle.
class LiveTurn {
  const LiveTurn({
    required this.id,
    required this.speakerSide,
    required this.detectedLang,
    required this.targetLang,
    required this.originalText,
    this.reading,
    required this.translatedText,
    required this.createdAt,
    this.timestampMs,
  });

  /// `'left'`, `'right'`, hoặc `'subtitle'`.
  final String speakerSide;
  final String id;
  final String detectedLang;
  final String targetLang;
  final String originalText;

  /// Furigana/Romaji nếu câu gốc hoặc bản dịch liên quan tiếng Nhật.
  final String? reading;
  final String translatedText;
  final DateTime createdAt;
  final int? timestampMs;

  LiveTurn copyWith({
    String? id,
    String? speakerSide,
    String? detectedLang,
    String? targetLang,
    String? originalText,
    String? reading,
    bool clearReading = false,
    String? translatedText,
    DateTime? createdAt,
    int? timestampMs,
  }) {
    return LiveTurn(
      id: id ?? this.id,
      speakerSide: speakerSide ?? this.speakerSide,
      detectedLang: detectedLang ?? this.detectedLang,
      targetLang: targetLang ?? this.targetLang,
      originalText: originalText ?? this.originalText,
      reading: clearReading ? null : (reading ?? this.reading),
      translatedText: translatedText ?? this.translatedText,
      createdAt: createdAt ?? this.createdAt,
      timestampMs: timestampMs ?? this.timestampMs,
    );
  }

  factory LiveTurn.fromJson(Map<String, dynamic> json) {
    final createdRaw = json['createdAt'] ?? json['created_at'];
    DateTime createdAt;
    if (createdRaw is int) {
      createdAt = DateTime.fromMillisecondsSinceEpoch(createdRaw);
    } else if (createdRaw is String) {
      createdAt = DateTime.tryParse(createdRaw) ?? DateTime.now();
    } else {
      createdAt = DateTime.now();
    }

    return LiveTurn(
      id: (json['id'] ?? '').toString(),
      speakerSide: (json['speakerSide'] ?? json['speaker_side'] ?? 'subtitle')
          .toString(),
      detectedLang: AppFormatters.normalizeLangCode(
        (json['detectedLang'] ?? json['detected_lang'])?.toString(),
      ),
      targetLang: AppFormatters.normalizeLangCode(
        (json['targetLang'] ?? json['target_lang'])?.toString(),
      ),
      originalText:
          (json['originalText'] ?? json['original_text'] ?? '').toString().trim(),
      reading: JsonUtils.nullableString(json['reading']),
      translatedText: (json['translatedText'] ?? json['translated_text'] ?? '')
          .toString()
          .trim(),
      createdAt: createdAt,
      timestampMs: json['timestampMs'] != null
          ? JsonUtils.parseInt(json['timestampMs'])
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'speakerSide': speakerSide,
        'detectedLang': detectedLang,
        'targetLang': targetLang,
        'originalText': originalText,
        'reading': reading,
        'translatedText': translatedText,
        'createdAt': createdAt.toIso8601String(),
        'timestampMs': timestampMs,
      };
}
