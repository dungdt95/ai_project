import 'category.dart';

/// Ô ảnh AI đề xuất chụp thêm (PLAN §4.3).
class SuggestedShot {
  const SuggestedShot({this.slotId, required this.title, this.reason = ''});

  final String? slotId;
  final String title;
  final String reason;

  Map<String, Object?> toJson() => {
    'slotId': slotId,
    'title': title,
    'reason': reason,
  };
}

/// Kết quả bước 1 — nhận dạng (PLAN §4.3). Tạo qua `parseIdentify` trong ai_validators.dart.
class IdentifyResult {
  const IdentifyResult({
    required this.isAnalyzable,
    this.notAnalyzableReason,
    required this.categoryId,
    required this.name,
    this.scientificName,
    this.brand,
    this.model,
    this.variety,
    this.keyFeatures = const [],
    required this.identifyConfidence,
    this.possiblyDangerous = false,
    this.suggestedModules = const [],
    this.suggestedShots = const [],
  });

  final bool isAnalyzable;
  final String? notAnalyzableReason;
  final String categoryId;
  final String name;
  final String? scientificName;
  final String? brand;
  final String? model;
  final String? variety;
  final List<String> keyFeatures;

  /// 0–100.
  final int identifyConfidence;
  final bool possiblyDangerous;

  /// Chỉ có nghĩa với danh mục "other".
  final List<CategoryModule> suggestedModules;
  final List<SuggestedShot> suggestedShots;

  /// Nhận dạng chưa chắc chắn (PLAN §4.6 luật 5).
  bool get isUncertain => identifyConfidence < 40;

  Map<String, Object?> toJson() => {
    'isAnalyzable': isAnalyzable,
    'notAnalyzableReason': notAnalyzableReason,
    'categoryId': categoryId,
    'name': name,
    'scientificName': scientificName,
    'brand': brand,
    'model': model,
    'variety': variety,
    'keyFeatures': keyFeatures,
    'identifyConfidence': identifyConfidence,
    'possiblyDangerous': possiblyDangerous,
    'suggestedModules': [for (final m in suggestedModules) m.name],
    'suggestedShots': [for (final s in suggestedShots) s.toJson()],
  };

  /// Chuỗi (chưa bỏ dấu) đưa vào `search_text`: tên, khoa học, giống, hãng, mẫu.
  String get searchTerms => [
    name,
    scientificName,
    variety,
    brand,
    model,
  ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' ');
}

/// Lấy các cụm tìm kiếm từ JSON nhận dạng đã lưu; dữ liệu lạ → chuỗi rỗng.
String identifySearchTerms(Object? json) {
  if (json is! Map) return '';
  return [
    for (final k in const [
      'name',
      'scientificName',
      'variety',
      'brand',
      'model',
    ])
      if (json[k] is String && (json[k] as String).trim().isNotEmpty)
        json[k] as String,
  ].join(' ');
}

/// Id ô ảnh tạm cho góc chụp AI đề xuất thứ [index] (lưu trong `check_photos.slot_id`).
String suggestedSlotId(int index) => 'sug_$index';
