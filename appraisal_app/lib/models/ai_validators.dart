import 'analysis_modules.dart';
import 'analysis_result.dart';
import 'category.dart';
import 'identify_result.dart';

/// JSON AI sai cấu trúc không dùng được. Là [FormatException] để
/// `GeminiClient.generateStructured` tự thử lại đúng 1 lần.
class AiResultFormatException extends FormatException {
  const AiResultFormatException(super.message);
}

/// Module AI được phép trả ở bước 2 (identify nằm ở bước 1; price thuộc M3).
const List<CategoryModule> analysisModuleOrder = [
  CategoryModule.health,
  CategoryModule.condition,
  CategoryModule.authenticity,
  CategoryModule.care,
];

// ---- đọc từng trường, không bao giờ ném TypeError ----

String? _str(Object? v) {
  if (v is! String) return null;
  final t = v.trim();
  return t.isEmpty ? null : t;
}

List<String> _strList(Object? v) {
  if (v is! List) return const [];
  return [
    for (final e in v)
      if (e is String && e.trim().isNotEmpty) e.trim(),
  ];
}

List<Map<String, Object?>> _objList(Object? v) {
  if (v is! List) return const [];
  return [
    for (final e in v)
      if (e is Map) _asMap(e),
  ];
}

Map<String, Object?> _asMap(Map<Object?, Object?> m) => {
  for (final e in m.entries)
    if (e.key case final String k) k: e.value,
};

int _percent(Object? v, {int fallback = 0}) {
  final n = v is String ? num.tryParse(v.trim()) : v;
  if (n is! num || n.isNaN || n.isInfinite) return fallback;
  return n.round().clamp(0, 100);
}

/// `photoIndex` hợp lệ là số nguyên trong 1..[photoCount] (không giới hạn nếu null).
int? _photoIndex(Object? v, int? photoCount) {
  if (v is! num || v.isNaN || v.isInfinite) return null;
  if (v != v.truncateToDouble()) return null;
  final i = v.toInt();
  if (i < 1) return null;
  if (photoCount != null && i > photoCount) return null;
  return i;
}

Map<String, Object?> _root(Object? json, String what) {
  if (json is! Map) {
    throw AiResultFormatException(
      'Kết quả $what của AI không phải một đối tượng.',
    );
  }
  return _asMap(json);
}

/// Kiểm tra kết quả bước 1. [categoryIds] = danh mục hợp lệ (null = chấp nhận mọi id);
/// danh mục lạ → dùng [fallbackCategoryId].
IdentifyResult parseIdentify(
  Object? json, {
  Set<String>? categoryIds,
  required String fallbackCategoryId,
}) {
  final m = _root(json, 'nhận dạng');
  final analyzable = m['isAnalyzable'] is bool
      ? m['isAnalyzable'] as bool
      : true;
  final name = _str(m['name']) ?? '';
  if (analyzable && name.isEmpty) {
    throw const AiResultFormatException('AI không trả tên nhận dạng.');
  }
  final cat = _str(m['categoryId']);
  final categoryId =
      cat != null && (categoryIds == null || categoryIds.contains(cat))
      ? cat
      : fallbackCategoryId;
  final modules = <CategoryModule>[];
  for (final s in _strList(m['suggestedModules'])) {
    for (final mod in analysisModuleOrder) {
      if (mod.name == s && !modules.contains(mod)) modules.add(mod);
    }
  }
  final shots = <SuggestedShot>[];
  for (final o in _objList(m['suggestedShots'])) {
    final title = _str(o['title']);
    if (title == null) continue;
    shots.add(
      SuggestedShot(
        slotId: _str(o['slotId']),
        title: title,
        reason: _str(o['reason']) ?? '',
      ),
    );
  }
  return IdentifyResult(
    isAnalyzable: analyzable,
    notAnalyzableReason: analyzable
        ? null
        : (_str(m['notAnalyzableReason']) ??
              'Ảnh chưa đủ rõ hoặc không phù hợp để phân tích.'),
    categoryId: categoryId,
    name: name,
    scientificName: _str(m['scientificName']),
    brand: _str(m['brand']),
    model: _str(m['model']),
    variety: _str(m['variety']),
    keyFeatures: _strList(m['keyFeatures']),
    identifyConfidence: _percent(m['identifyConfidence']),
    possiblyDangerous: m['possiblyDangerous'] == true,
    suggestedModules: modules,
    suggestedShots: shots,
  );
}

/// Kiểm tra kết quả bước 2. [requiredModules] = module phải có (thiếu → lỗi) và
/// module ngoài danh sách bị bỏ; null = giữ mọi module có mặt (khi đọc lại từ DB).
/// [photoCount] = số ảnh đã gửi để kiểm `photoIndex`.
/// [allowComparison] = false bỏ module `comparison` (chưa có lần kiểm tra trước).
AnalysisResult parseAnalysis(
  Object? json, {
  Set<CategoryModule>? requiredModules,
  int? photoCount,
  bool allowComparison = true,
}) {
  final m = _root(json, 'phân tích');
  final summary = _str(m['summary']);
  if (summary == null) {
    throw const AiResultFormatException('AI không trả phần tóm tắt.');
  }

  Map<String, Object?>? module(CategoryModule mod) {
    final wanted = requiredModules == null || requiredModules.contains(mod);
    final raw = m[mod.name];
    if (!wanted) return null;
    if (raw is Map) return _asMap(raw);
    if (requiredModules != null) {
      throw AiResultFormatException('AI thiếu phần "${mod.name}".');
    }
    return null;
  }

  final health = module(CategoryModule.health);
  final condition = module(CategoryModule.condition);
  final auth = module(CategoryModule.authenticity);
  final care = module(CategoryModule.care);
  // So sánh là tuỳ chọn: AI bỏ sót thì chỉ mất thẻ So sánh, không làm hỏng kết quả.
  final comparison = allowComparison && m['comparison'] is Map
      ? _asMap(m['comparison'] as Map)
      : null;

  return AnalysisResult(
    summary: summary,
    confidence: _percent(m['confidence']),
    missingInfo: _strList(m['missingInfo']),
    recommendations: _strList(m['recommendations']),
    health: health == null ? null : _health(health, photoCount),
    condition: condition == null ? null : _condition(condition, photoCount),
    authenticity: auth == null ? null : _authenticity(auth, photoCount),
    care: care == null ? null : _care(care),
    comparison: comparison == null
        ? null
        : ComparisonModule(
            trend: ComparisonTrend.parse(comparison['trend']),
            notes: _str(comparison['notes']) ?? '',
          ),
    photoIds: _strList(m['photoIds']),
  );
}

HealthModule _health(Map<String, Object?> m, int? photoCount) {
  return HealthModule(
    status: HealthStatus.parse(m['status']),
    urgency: Urgency.parse(m['urgency']),
    issues: [
      for (final o in _objList(m['issues']))
        if (_str(o['name']) case final name?)
          HealthIssue(
            name: name,
            evidence: _str(o['evidence']) ?? '',
            likelyCauses: _strList(o['likelyCauses']),
            severity: Severity.parse(o['severity']),
            photoIndex: _photoIndex(o['photoIndex'], photoCount),
          ),
    ],
    actions: [
      for (final o in _objList(m['actions']))
        if (_str(o['text']) case final text?)
          HealthAction(
            text: text,
            priority: ActionPriority.parse(o['priority']),
          ),
    ],
  );
}

ConditionModule _condition(Map<String, Object?> m, int? photoCount) {
  return ConditionModule(
    grade: ConditionGrade.parse(m['grade']),
    description: _str(m['description']) ?? '',
    defects: [
      for (final o in _objList(m['defects']))
        if (_str(o['text']) case final text?)
          ConditionDefect(
            text: text,
            photoIndex: _photoIndex(o['photoIndex'], photoCount),
          ),
    ],
  );
}

AuthenticityModule _authenticity(Map<String, Object?> m, int? photoCount) {
  return AuthenticityModule(
    verdict: AuthVerdict.parse(m['verdict']),
    checkpoints: [
      for (final o in _objList(m['checkpoints']))
        if (_str(o['name']) case final name?)
          Checkpoint(
            name: name,
            observation: _str(o['observation']) ?? '',
            result: CheckpointResult.parse(o['result']),
            photoIndex: _photoIndex(o['photoIndex'], photoCount),
          ),
    ],
    redFlags: _strList(m['redFlags']),
  );
}

CareModule _care(Map<String, Object?> m) =>
    CareModule(tips: _strList(m['tips']), warnings: _strList(m['warnings']));
