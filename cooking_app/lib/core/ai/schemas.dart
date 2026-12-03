/// responseSchema (tập con OpenAPI của Gemini) cho các tác vụ trả JSON.
class AiSchemas {
  const AiSchemas._();

  static const Map<String, Object?> _str = {'type': 'STRING'};

  static const Map<String, Object?> scanResult = {
    'type': 'OBJECT',
    'properties': {
      'ingredients': {'type': 'ARRAY', 'items': _str},
      'suggestions': {
        'type': 'ARRAY',
        'items': {
          'type': 'OBJECT',
          'properties': {
            'name': _str,
            'reason': _str,
            'totalMinutes': {'type': 'INTEGER'},
            'difficulty': {
              'type': 'STRING',
              'enum': ['easy', 'medium', 'hard'],
            },
          },
          'required': ['name', 'reason', 'totalMinutes', 'difficulty'],
        },
      },
    },
    'required': ['ingredients', 'suggestions'],
  };

  static const Map<String, Object?> mealPlan = {
    'type': 'OBJECT',
    'properties': {
      'plan': {
        'type': 'ARRAY',
        'items': {
          'type': 'OBJECT',
          'properties': {
            'date': _str,
            'meal': {
              'type': 'STRING',
              'enum': ['breakfast', 'lunch', 'dinner'],
            },
            'recipeId': _str,
            'reason': _str,
          },
          'required': ['date', 'meal', 'recipeId', 'reason'],
        },
      },
    },
    'required': ['plan'],
  };

  static const Map<String, Object?> recipe = {
    'type': 'OBJECT',
    'properties': {
      'title': _str,
      'description': _str,
      'category': {
        'type': 'STRING',
        'enum': ['man', 'canh', 'xao', 'sang', 'trang_mieng', 'khac'],
      },
      'region': {
        'type': 'STRING',
        'enum': ['bac', 'trung', 'nam', 'chung'],
      },
      'difficulty': {
        'type': 'STRING',
        'enum': ['easy', 'medium', 'hard'],
      },
      'mealTypes': {
        'type': 'ARRAY',
        'items': {
          'type': 'STRING',
          'enum': ['breakfast', 'lunch', 'dinner'],
        },
      },
      'prepTimeMinutes': {'type': 'INTEGER'},
      'cookTimeMinutes': {'type': 'INTEGER'},
      'baseServings': {'type': 'INTEGER'},
      'ingredients': {
        'type': 'ARRAY',
        'items': {
          'type': 'OBJECT',
          'properties': {
            'name': _str,
            'quantity': {'type': 'NUMBER', 'nullable': true},
            'unit': _str,
            'isOptional': {'type': 'BOOLEAN'},
            'substituteHint': {'type': 'STRING', 'nullable': true},
          },
          'required': ['name', 'quantity', 'unit'],
        },
      },
      'steps': {
        'type': 'ARRAY',
        'items': {
          'type': 'OBJECT',
          'properties': {
            'title': _str,
            'instruction': _str,
            'tip': {'type': 'STRING', 'nullable': true},
            'durationSeconds': {'type': 'INTEGER'},
          },
          'required': ['title', 'instruction', 'durationSeconds'],
        },
      },
    },
    'required': [
      'title',
      'category',
      'difficulty',
      'prepTimeMinutes',
      'cookTimeMinutes',
      'baseServings',
      'ingredients',
      'steps',
    ],
  };

  /// Cùng schema Recipe Phase 1 + cờ `notRecipe` (nội dung không phải công thức):
  /// khi đó chỉ có `notRecipe`, nên bỏ `required` để AI không phải bịa các trường khác.
  static final Map<String, Object?> importRecipe = {
    'type': 'OBJECT',
    'properties': {
      ...(recipe['properties']! as Map<String, Object?>),
      'notRecipe': {'type': 'BOOLEAN'},
    },
  };
}
