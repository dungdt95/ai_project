import 'package:uuid/uuid.dart';

import '../core/utils/meal_time.dart';
import 'recipe.dart';
import 'recipe_enums.dart';
import 'recipe_format_exception.dart';

/// Kiểm tra + chuẩn hoá JSON công thức (seed, AI, DB). PLAN §3.4.
/// Mặc định nghiêm ngặt; [lenient] (dùng cho kết quả AI) map enum lạ về giá trị mặc định.
class RecipeValidator {
  const RecipeValidator._();

  static const int maxDurationSeconds = 6 * 3600;

  static Recipe parse(Object? json, {bool lenient = false}) {
    if (json is! Map) {
      throw const RecipeFormatException(
        'recipe',
        'Dữ liệu công thức không phải là một đối tượng.',
      );
    }
    final m = json.cast<String, Object?>();

    final title = _string(
      m['title'],
      'title',
      'Thiếu tên món.',
      required: true,
    )!;
    final id =
        _string(m['id'], 'id', 'Thiếu mã món.', required: !lenient) ??
        'draft-${const Uuid().v4()}';

    final category = _enum(
      m['category'],
      'category',
      RecipeCategoryX.parse,
      lenient ? RecipeCategory.khac : null,
      'Nhóm món không hợp lệ.',
    );
    final region = _enum(
      m['region'],
      'region',
      RecipeRegionX.parse,
      lenient ? RecipeRegion.chung : null,
      'Vùng miền không hợp lệ.',
    );
    final difficulty = _enum(
      m['difficulty'],
      'difficulty',
      DifficultyX.parse,
      lenient ? Difficulty.medium : null,
      'Độ khó không hợp lệ.',
    );
    final source = _enum(
      m['source'],
      'source',
      RecipeSourceX.parse,
      lenient ? RecipeSource.aiSaved : null,
      'Nguồn món không hợp lệ.',
    );

    final mealTypes = _mealTypes(m['mealTypes'], lenient);

    final baseServings = _int(
      m['baseServings'],
      'baseServings',
      fallback: lenient ? 4 : null,
      min: 1,
      max: 20,
      rangeMessage: 'Số người phải từ 1 đến 20.',
    );

    final ingredients = _ingredients(m['ingredients']);
    final steps = _steps(m['steps']);

    return Recipe(
      id: id,
      schemaVersion: 1,
      source: source,
      title: title,
      description: _string(m['description'], 'description', '') ?? '',
      category: category,
      region: region,
      difficulty: difficulty,
      mealTypes: mealTypes,
      tags: _stringList(m['tags'], 'tags'),
      prepTimeMinutes: _int(
        m['prepTimeMinutes'],
        'prepTimeMinutes',
        fallback: 0,
        min: 0,
        max: 24 * 60,
        rangeMessage: 'Thời gian chuẩn bị không hợp lệ.',
      ),
      cookTimeMinutes: _int(
        m['cookTimeMinutes'],
        'cookTimeMinutes',
        fallback: 0,
        min: 0,
        max: 24 * 60,
        rangeMessage: 'Thời gian nấu không hợp lệ.',
      ),
      baseServings: baseServings,
      ingredients: ingredients,
      steps: steps,
      createdAtMs: _int(
        m['createdAtMs'],
        'createdAtMs',
        fallback: 0,
        min: 0,
        max: 1 << 52,
        rangeMessage: 'Thời điểm tạo không hợp lệ.',
      ),
      sourceUrl: _sourceUrl(m['sourceUrl']),
    );
  }

  /// Chỉ nhận http(s); giá trị lạ bị bỏ qua (trường tuỳ chọn, không làm hỏng món).
  static String? _sourceUrl(Object? v) {
    if (v is! String) return null;
    final s = v.trim();
    if (s.length > 2000) return null;
    final uri = Uri.tryParse(s);
    if (uri == null || !uri.hasAuthority) return null;
    return uri.scheme == 'http' || uri.scheme == 'https' ? s : null;
  }

  static String? _string(
    Object? v,
    String path,
    String message, {
    bool required = false,
  }) {
    if (v == null) {
      if (required) {
        throw RecipeFormatException(path, message);
      }
      return null;
    }
    if (v is! String) {
      throw RecipeFormatException(path, 'Giá trị phải là chuỗi.');
    }
    final s = v.trim();
    if (s.isEmpty) {
      if (required) {
        throw RecipeFormatException(path, message);
      }
      return null;
    }
    return s;
  }

  static T _enum<T>(
    Object? v,
    String path,
    T? Function(Object?) parser,
    T? fallback,
    String message,
  ) {
    final parsed = parser(v);
    if (parsed != null) {
      return parsed;
    }
    if (fallback != null) {
      return fallback;
    }
    throw RecipeFormatException(
      path,
      v == null ? 'Thiếu trường bắt buộc: $path.' : message,
    );
  }

  static int _int(
    Object? v,
    String path, {
    int? fallback,
    required int min,
    required int max,
    required String rangeMessage,
  }) {
    if (v == null) {
      if (fallback != null) {
        return fallback;
      }
      throw RecipeFormatException(path, 'Thiếu trường bắt buộc: $path.');
    }
    if (v is! num || v.isNaN || v.isInfinite) {
      throw RecipeFormatException(path, 'Giá trị phải là số.');
    }
    final n = v.round();
    if (n < min || n > max) {
      throw RecipeFormatException(path, rangeMessage);
    }
    return n;
  }

  static List<MealType> _mealTypes(Object? v, bool lenient) {
    final result = <MealType>[];
    if (v != null) {
      if (v is! List) {
        throw const RecipeFormatException(
          'mealTypes',
          'Danh sách bữa ăn không hợp lệ.',
        );
      }
      for (var i = 0; i < v.length; i++) {
        final parsed = parseMealType(v[i]);
        if (parsed == null) {
          if (lenient) {
            continue;
          }
          throw RecipeFormatException('mealTypes[$i]', 'Bữa ăn không hợp lệ.');
        }
        if (!result.contains(parsed)) result.add(parsed);
      }
    }
    if (result.isEmpty && lenient) {
      return [MealType.lunch, MealType.dinner];
    }
    return result;
  }

  static List<String> _stringList(Object? v, String path) {
    if (v == null) {
      return const [];
    }
    if (v is! List) {
      throw RecipeFormatException(path, 'Phải là danh sách chuỗi.');
    }
    return [
      for (final e in v)
        if (e is String && e.trim().isNotEmpty) e.trim(),
    ];
  }

  static List<Ingredient> _ingredients(Object? v) {
    if (v is! List) {
      throw const RecipeFormatException(
        'ingredients',
        'Thiếu danh sách nguyên liệu.',
      );
    }
    final result = <Ingredient>[];
    for (var i = 0; i < v.length; i++) {
      final raw = v[i];
      final path = 'ingredients[$i]';
      if (raw is! Map) {
        throw RecipeFormatException(path, 'Nguyên liệu không hợp lệ.');
      }
      final name = _string(raw['name'], '$path.name', '', required: false);
      if (name == null) continue; // tự sửa: bỏ nguyên liệu tên rỗng
      final q = raw['quantity'];
      double? quantity;
      if (q != null) {
        if (q is! num || q.isNaN || q.isInfinite) {
          throw RecipeFormatException(
            '$path.quantity',
            'Định lượng phải là số.',
          );
        }
        if (q < 0) {
          throw RecipeFormatException(
            '$path.quantity',
            'Định lượng không được âm.',
          );
        }
        quantity = q.toDouble();
      }
      result.add(
        Ingredient(
          name: name,
          quantity: quantity,
          unit: _string(raw['unit'], '$path.unit', '') ?? '',
          isOptional: raw['isOptional'] == true,
          substituteHint: _string(
            raw['substituteHint'],
            '$path.substituteHint',
            '',
          ),
        ),
      );
    }
    if (result.isEmpty) {
      throw const RecipeFormatException(
        'ingredients',
        'Công thức chưa có nguyên liệu nào.',
      );
    }
    return result;
  }

  static List<RecipeStep> _steps(Object? v) {
    if (v is! List) {
      throw const RecipeFormatException('steps', 'Thiếu danh sách các bước.');
    }
    if (v.isEmpty) {
      throw const RecipeFormatException('steps', 'Công thức chưa có bước nào.');
    }
    final result = <RecipeStep>[];
    for (var i = 0; i < v.length; i++) {
      final raw = v[i];
      final path = 'steps[$i]';
      if (raw is! Map) {
        throw RecipeFormatException(path, 'Bước nấu không hợp lệ.');
      }
      final instruction = _string(
        raw['instruction'],
        '$path.instruction',
        'Bước thiếu nội dung hướng dẫn.',
        required: true,
      )!;
      final duration = _int(
        raw['durationSeconds'],
        '$path.durationSeconds',
        fallback: 0,
        min: 0,
        max: maxDurationSeconds,
        rangeMessage: 'Thời gian hẹn giờ phải từ 0 đến 6 giờ.',
      );
      result.add(
        RecipeStep(
          order: i + 1, // tự sửa: đánh lại thứ tự theo mảng
          title: _string(raw['title'], '$path.title', '') ?? '',
          instruction: instruction,
          tip: _string(raw['tip'], '$path.tip', ''),
          durationSeconds: duration,
        ),
      );
    }
    return result;
  }
}
