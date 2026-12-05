import '../../models/ai_validators.dart';
import '../../models/category.dart';
import '../../models/identify_result.dart';

/// Dựng `responseSchema` Gemini (kiểu OpenAPI viết hoa). Chỉ chứa module đang bật (PLAN §4.4).
class SchemaBuilder {
  const SchemaBuilder._();

  static const Map<String, Object?> _str = {'type': 'STRING'};
  static const Map<String, Object?> _nullStr = {
    'type': 'STRING',
    'nullable': true,
  };
  static const Map<String, Object?> _int = {'type': 'INTEGER'};
  static const Map<String, Object?> _nullInt = {
    'type': 'INTEGER',
    'nullable': true,
  };
  static const Map<String, Object?> _bool = {'type': 'BOOLEAN'};
  static const Map<String, Object?> _strList = {'type': 'ARRAY', 'items': _str};

  static Map<String, Object?> _enum(List<String> values) => {
    'type': 'STRING',
    'enum': values,
  };

  static Map<String, Object?> _object(
    Map<String, Object?> properties, {
    required List<String> required,
  }) => {'type': 'OBJECT', 'properties': properties, 'required': required};

  static Map<String, Object?> _list(Map<String, Object?> item) => {
    'type': 'ARRAY',
    'items': item,
  };

  /// Schema bước 1 — nhận dạng; [categoryIds] là các danh mục hợp lệ.
  static Map<String, Object?> identify({required List<String> categoryIds}) =>
      _object(
        {
          'isAnalyzable': _bool,
          'notAnalyzableReason': _nullStr,
          'categoryId': _enum(categoryIds),
          'name': _str,
          'scientificName': _nullStr,
          'brand': _nullStr,
          'model': _nullStr,
          'variety': _nullStr,
          'keyFeatures': _strList,
          'identifyConfidence': _int,
          'possiblyDangerous': _bool,
          'suggestedModules': _list(
            _enum([for (final m in analysisModuleOrder) m.name]),
          ),
          'suggestedShots': _list(
            _object(
              {'slotId': _nullStr, 'title': _str, 'reason': _str},
              required: ['title', 'reason'],
            ),
          ),
        },
        required: [
          'isAnalyzable',
          'categoryId',
          'name',
          'keyFeatures',
          'identifyConfidence',
          'possiblyDangerous',
        ],
      );

  /// Schema bước 2 — chỉ gồm các module trong [modules] (identify/price bị bỏ qua).
  /// [withComparison] chỉ bật khi hồ sơ đã có lần kiểm tra trước (PLAN §4.8).
  static Map<String, Object?> analysis({
    required Iterable<CategoryModule> modules,
    bool withComparison = false,
  }) {
    final enabled = [
      for (final m in analysisModuleOrder)
        if (modules.contains(m)) m,
    ];
    return _object(
      {
        'summary': _str,
        'confidence': _int,
        'missingInfo': _strList,
        'recommendations': _strList,
        for (final m in enabled) m.name: _module(m),
        if (withComparison) 'comparison': _comparison,
      },
      required: [
        'summary',
        'confidence',
        'missingInfo',
        'recommendations',
        for (final m in enabled) m.name,
        if (withComparison) 'comparison',
      ],
    );
  }

  static final Map<String, Object?> _comparison = _object(
    {
      'trend': _enum(['improved', 'same', 'worse', 'unknown']),
      'notes': _str,
    },
    required: ['trend', 'notes'],
  );

  static Map<String, Object?> _module(CategoryModule m) => switch (m) {
    CategoryModule.health => _object(
      {
        'status': _enum([
          'healthy',
          'minor_issues',
          'unhealthy',
          'critical',
          'unknown',
        ]),
        'urgency': _enum(['none', 'monitor', 'soon', 'urgent']),
        'issues': _list(
          _object(
            {
              'name': _str,
              'evidence': _str,
              'likelyCauses': _strList,
              'severity': _enum(['low', 'medium', 'high']),
              'photoIndex': _nullInt,
            },
            required: ['name', 'evidence', 'likelyCauses', 'severity'],
          ),
        ),
        'actions': _list(
          _object(
            {
              'text': _str,
              'priority': _enum(['now', 'soon', 'routine']),
            },
            required: ['text', 'priority'],
          ),
        ),
      },
      required: ['status', 'urgency', 'issues', 'actions'],
    ),
    CategoryModule.condition => _object(
      {
        'grade': _enum(['A', 'B', 'C', 'D', 'E']),
        'description': _str,
        'defects': _list(
          _object({'text': _str, 'photoIndex': _nullInt}, required: ['text']),
        ),
      },
      required: ['grade', 'description', 'defects'],
    ),
    CategoryModule.authenticity => _object(
      {
        'verdict': _enum([
          'likely_authentic',
          'suspicious',
          'likely_fake',
          'inconclusive',
        ]),
        'checkpoints': _list(
          _object(
            {
              'name': _str,
              'observation': _str,
              'result': _enum(['pass', 'concern', 'fail', 'not_visible']),
              'photoIndex': _nullInt,
            },
            required: ['name', 'observation', 'result'],
          ),
        ),
        'redFlags': _strList,
      },
      required: ['verdict', 'checkpoints', 'redFlags'],
    ),
    CategoryModule.care => _object(
      {'tips': _strList, 'warnings': _strList},
      required: ['tips', 'warnings'],
    ),
    // identify nằm ở bước 1, price để M3: không bao giờ vào schema bước 2.
    CategoryModule.identify || CategoryModule.price => throw ArgumentError(
      'Module "${m.name}" không thuộc schema bước 2.',
    ),
  };

  /// Module phân tích ở bước 2 của một danh mục (PLAN §3.3, §4.4), theo thứ tự cố định.
  /// Danh mục "other": lấy `suggestedModules` hợp lệ, rỗng thì mặc định `care`.
  /// `price` chưa làm ở M2 nên bị bỏ qua.
  static List<CategoryModule> modulesFor({
    required Category category,
    required Map<String, Object?> answers,
    required IdentifyResult identify,
  }) {
    final Set<CategoryModule> chosen;
    if (category.id == 'other') {
      chosen = {
        for (final m in identify.suggestedModules)
          if (category.optionalModules.contains(m)) m,
      };
      if (chosen.isEmpty) chosen.add(CategoryModule.care);
    } else {
      chosen = category.enabledModules(answers).toSet();
    }
    return [
      for (final m in analysisModuleOrder)
        if (chosen.contains(m)) m,
    ];
  }
}
