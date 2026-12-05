import 'analysis_modules.dart';

/// Dải tin cậy hiển thị (PLAN §4.6): 0–39 Thấp, 40–69 Trung bình, 70–100 Cao.
enum ConfidenceBand {
  low('Thấp'),
  medium('Trung bình'),
  high('Cao');

  const ConfidenceBand(this.label);
  final String label;

  static ConfidenceBand of(int confidence) => confidence >= 70
      ? high
      : confidence >= 40
      ? medium
      : low;
}

/// Kết quả bước 2 (PLAN §4.4) sau validator (và sau policy khi đã lưu).
/// Chỉ module đang bật mới khác null. Tạo qua `parseAnalysis` trong ai_validators.dart.
class AnalysisResult {
  const AnalysisResult({
    required this.summary,
    required this.confidence,
    this.missingInfo = const [],
    this.recommendations = const [],
    this.health,
    this.condition,
    this.authenticity,
    this.care,
    this.comparison,
    this.photoIds = const [],
  });

  final String summary;

  /// 0–100.
  final int confidence;
  final List<String> missingInfo;
  final List<String> recommendations;
  final HealthModule? health;
  final ConditionModule? condition;
  final AuthenticityModule? authenticity;
  final CareModule? care;

  /// Chỉ có khi hồ sơ đã có lần kiểm tra trước (PLAN §4.8).
  final ComparisonModule? comparison;

  /// Id ảnh theo đúng thứ tự "Ảnh 1, Ảnh 2…" đã gửi AI, để `photoIndex` trỏ lại ảnh.
  final List<String> photoIds;

  /// Id ảnh theo `photoIndex` (bắt đầu từ 1), null nếu ngoài phạm vi.
  String? photoIdAt(int? photoIndex) {
    if (photoIndex == null || photoIndex < 1 || photoIndex > photoIds.length) {
      return null;
    }
    return photoIds[photoIndex - 1];
  }

  AnalysisResult copyWith({
    String? summary,
    int? confidence,
    List<String>? recommendations,
    HealthModule? health,
    AuthenticityModule? authenticity,
    CareModule? care,
    ComparisonModule? comparison,
    List<String>? photoIds,
  }) => AnalysisResult(
    summary: summary ?? this.summary,
    confidence: confidence ?? this.confidence,
    missingInfo: missingInfo,
    recommendations: recommendations ?? this.recommendations,
    health: health ?? this.health,
    condition: condition,
    authenticity: authenticity ?? this.authenticity,
    care: care ?? this.care,
    comparison: comparison ?? this.comparison,
    photoIds: photoIds ?? this.photoIds,
  );

  Map<String, Object?> toJson() => {
    'summary': summary,
    'confidence': confidence,
    'missingInfo': missingInfo,
    'recommendations': recommendations,
    if (health != null) 'health': health!.toJson(),
    if (condition != null) 'condition': condition!.toJson(),
    if (authenticity != null) 'authenticity': authenticity!.toJson(),
    if (care != null) 'care': care!.toJson(),
    if (comparison != null) 'comparison': comparison!.toJson(),
    'photoIds': photoIds,
  };

  /// Nhãn trạng thái ngắn cho thẻ hồ sơ (PLAN §5); null nếu không đủ dữ liệu.
  String? get statusLabel {
    final parts = <String>[];
    final h = health;
    if (h != null) {
      final label = _healthLabel(h);
      if (label != null) parts.add(label);
    }
    final g = condition?.grade;
    if (g != null) parts.add('Hạng ${g.letter}');
    final a = authenticity;
    if (a != null && a.verdict != AuthVerdict.inconclusive) {
      parts.add(switch (a.verdict) {
        AuthVerdict.likelyAuthentic => 'Có vẻ thật',
        AuthVerdict.suspicious => 'Nghi vấn',
        AuthVerdict.likelyFake => 'Có vẻ giả',
        AuthVerdict.inconclusive => '',
      });
    }
    return parts.isEmpty ? null : parts.join(' · ');
  }

  static String? _healthLabel(HealthModule h) {
    if (h.urgency == Urgency.urgent || h.status == HealthStatus.critical) {
      return 'Khẩn cấp';
    }
    if (h.status == HealthStatus.unhealthy || h.urgency == Urgency.soon) {
      return 'Có vấn đề';
    }
    if (h.status == HealthStatus.minorIssues || h.urgency == Urgency.monitor) {
      return 'Cần chú ý';
    }
    if (h.status == HealthStatus.healthy) return 'Khoẻ';
    return null;
  }
}
