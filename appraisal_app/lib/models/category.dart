import 'json_reader.dart';

/// Module kết quả AI (PLAN §4.4). `price` là module tuỳ chọn riêng của quần áo (§4.7).
enum CategoryModule {
  identify,
  health,
  condition,
  authenticity,
  care,
  price;

  static CategoryModule parse(String id, String context) {
    for (final m in values) {
      if (m.name == id) return m;
    }
    throw DataFormatException('Module "$id" của $context không tồn tại.');
  }
}

enum QuestionType {
  choice,
  multi,
  text,
  bool;

  static QuestionType parse(String id, String context) {
    for (final t in values) {
      if (t.name == id) return t;
    }
    throw DataFormatException(
      'Kiểu câu hỏi "$id" của $context không hợp lệ (choice, multi, text, bool).',
    );
  }
}

/// Một ô ảnh cần chụp.
class PhotoSlot {
  const PhotoSlot({
    required this.id,
    required this.title,
    required this.tip,
    required this.required,
  });

  factory PhotoSlot.fromJson(Object? raw, String categoryId) {
    final r = JsonReader.of(raw, 'ô ảnh của danh mục "$categoryId"');
    final id = r.nonEmptyString('id');
    final ctx = 'ô ảnh "$id" của danh mục "$categoryId"';
    final slot = JsonReader(r.json, ctx);
    return PhotoSlot(
      id: id,
      title: slot.nonEmptyString('title'),
      tip: slot.optString('tip') ?? '',
      required: slot.boolean('required', orElse: false),
    );
  }

  final String id;
  final String title;
  final String tip;
  final bool required;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'tip': tip,
    'required': required,
  };
}

/// Một câu hỏi ngữ cảnh (luôn tuỳ chọn khi trả lời).
class Question {
  const Question({
    required this.id,
    required this.label,
    required this.type,
    this.options = const [],
    this.enablesModule,
  });

  factory Question.fromJson(Object? raw, String categoryId) {
    final r = JsonReader.of(raw, 'câu hỏi của danh mục "$categoryId"');
    final id = r.nonEmptyString('id');
    final ctx = 'câu hỏi "$id" của danh mục "$categoryId"';
    final q = JsonReader(r.json, ctx);
    final type = QuestionType.parse(q.string('type'), ctx);
    final options = q.stringList('options');
    if ((type == QuestionType.choice || type == QuestionType.multi) &&
        options.isEmpty) {
      throw DataFormatException(
        'Câu hỏi "$id" của danh mục "$categoryId" '
        'kiểu ${type.name} phải có danh sách lựa chọn (options).',
      );
    }
    final enables = q.optString('enablesModule');
    if (enables != null && type != QuestionType.bool) {
      throw DataFormatException(
        'Câu hỏi "$id" của danh mục "$categoryId": enablesModule chỉ dùng cho câu hỏi bool.',
      );
    }
    return Question(
      id: id,
      label: q.nonEmptyString('label'),
      type: type,
      options: options,
      enablesModule: enables == null
          ? null
          : CategoryModule.parse(enables, ctx),
    );
  }

  final String id;
  final String label;
  final QuestionType type;
  final List<String> options;
  final CategoryModule? enablesModule;

  Map<String, Object?> toJson() => {
    'id': id,
    'label': label,
    'type': type.name,
    if (options.isNotEmpty) 'options': options,
    if (enablesModule != null) 'enablesModule': enablesModule!.name,
  };
}

/// Danh mục (cây cảnh, động vật, quần áo, khác) khai báo trong `categories.json`.
class Category {
  const Category({
    required this.id,
    required this.name,
    required this.icon,
    required this.description,
    required this.modules,
    required this.optionalModules,
    required this.aiHints,
    required this.slots,
    required this.questions,
  });

  factory Category.fromJson(Object? raw) {
    final head = JsonReader.of(raw, 'danh mục');
    final id = head.nonEmptyString('id');
    final ctx = 'danh mục "$id"';
    final r = JsonReader(head.json, ctx);

    List<CategoryModule> modules(String key) => [
      for (final m in r.stringList(key)) CategoryModule.parse(m, ctx),
    ];

    final category = Category(
      id: id,
      name: r.nonEmptyString('name'),
      icon: r.optString('icon') ?? '',
      description: r.optString('description') ?? '',
      modules: List.unmodifiable(modules('modules')),
      optionalModules: List.unmodifiable(modules('optionalModules')),
      aiHints: r.optString('aiHints') ?? '',
      slots: List.unmodifiable([
        for (final s in r.list('slots')) PhotoSlot.fromJson(s, id),
      ]),
      questions: List.unmodifiable([
        for (final q in r.list('questions', required: false))
          Question.fromJson(q, id),
      ]),
    );
    category._validate();
    return category;
  }

  final String id;
  final String name;
  final String icon;
  final String description;
  final List<CategoryModule> modules;
  final List<CategoryModule> optionalModules;
  final String aiHints;
  final List<PhotoSlot> slots;
  final List<Question> questions;

  Iterable<PhotoSlot> get requiredSlots => slots.where((s) => s.required);

  PhotoSlot? slotById(String slotId) {
    for (final s in slots) {
      if (s.id == slotId) return s;
    }
    return null;
  }

  /// Module đang bật = module mặc định + module tuỳ chọn được bật bởi câu trả lời `true`.
  List<CategoryModule> enabledModules(Map<String, Object?> answers) {
    final result = [...modules];
    for (final q in questions) {
      final m = q.enablesModule;
      if (m != null && answers[q.id] == true && !result.contains(m)) {
        result.add(m);
      }
    }
    return result;
  }

  void _validate() {
    if (!modules.contains(CategoryModule.identify)) {
      throw DataFormatException('Danh mục "$id" phải có module "identify".');
    }
    if (slots.every((s) => !s.required)) {
      throw DataFormatException(
        'Danh mục "$id" phải có ít nhất một ô ảnh bắt buộc.',
      );
    }
    _requireUnique(slots.map((s) => s.id), 'ô ảnh', 'danh mục "$id"');
    _requireUnique(questions.map((q) => q.id), 'câu hỏi', 'danh mục "$id"');
    for (final q in questions) {
      final m = q.enablesModule;
      if (m != null && !optionalModules.contains(m)) {
        throw DataFormatException(
          'Câu hỏi "${q.id}" của danh mục "$id" bật module "${m.name}" '
          'nhưng module này không nằm trong optionalModules.',
        );
      }
    }
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'icon': icon,
    'description': description,
    'modules': [for (final m in modules) m.name],
    'optionalModules': [for (final m in optionalModules) m.name],
    'aiHints': aiHints,
    'slots': [for (final s in slots) s.toJson()],
    'questions': [for (final q in questions) q.toJson()],
  };
}

void _requireUnique(Iterable<String> ids, String what, String where) {
  final seen = <String>{};
  for (final id in ids) {
    if (!seen.add(id)) {
      throw DataFormatException('Trùng id $what "$id" trong $where.');
    }
  }
}

/// Toàn bộ nội dung `categories.json` đã kiểm tra hợp lệ.
class CategoryCatalog {
  CategoryCatalog._(this.version, this.categories);

  factory CategoryCatalog.fromJson(Object? raw) {
    final r = JsonReader.of(raw, 'danh mục (categories.json)');
    final categories = [
      for (final c in r.list('categories')) Category.fromJson(c),
    ];
    if (categories.isEmpty) {
      throw const DataFormatException('Danh sách danh mục đang trống.');
    }
    _requireUnique(categories.map((c) => c.id), 'danh mục', 'categories.json');
    return CategoryCatalog._(
      r.integer('version'),
      List.unmodifiable(categories),
    );
  }

  final int version;
  final List<Category> categories;

  Category? byId(String id) {
    for (final c in categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    'version': version,
    'categories': [for (final c in categories) c.toJson()],
  };
}
