import 'dart:convert';

import 'family_profile.dart';
import 'meal_plan_entry.dart';
import 'pantry_item.dart';
import 'recipe.dart';
import 'recipe_enums.dart';
import 'recipe_format_exception.dart';
import 'shopping_item.dart';
import 'skill.dart';
import 'stats_settings.dart';

/// File sao lưu sai định dạng; [message] tiếng Việt hiển thị thẳng cho người dùng.
class BackupFormatException implements Exception {
  const BackupFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Một lần nấu trong sao lưu (không kèm ảnh: file ảnh nằm trong máy).
class BackupLog {
  const BackupLog({
    required this.recipeId,
    required this.cookedAtMs,
    required this.servings,
    this.rating,
    this.note = '',
    this.aiFeedback,
  });

  final String recipeId;
  final int cookedAtMs;
  final int servings;
  final int? rating;
  final String note;
  final String? aiFeedback;

  Map<String, Object?> toJson() => {
    'recipeId': recipeId,
    'cookedAtMs': cookedAtMs,
    'servings': servings,
    'rating': rating,
    'note': note,
    'aiFeedback': aiFeedback,
  };

  static BackupLog? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['recipeId'];
    final at = json['cookedAtMs'];
    final servings = json['servings'];
    if (id is! String || id.isEmpty || at is! int || servings is! int) {
      return null;
    }
    final rating = json['rating'];
    final note = json['note'];
    final feedback = json['aiFeedback'];
    return BackupLog(
      recipeId: id,
      cookedAtMs: at,
      servings: servings,
      rating: rating is int && rating >= 1 && rating <= 5 ? rating : null,
      note: note is String ? note : '',
      aiFeedback: feedback is String && feedback.trim().isNotEmpty
          ? feedback
          : null,
    );
  }
}

/// Nội dung file `bepnha-backup-*.json` (PLAN_PHASE2 §5.3). KHÔNG có API key:
/// lớp này không biết tới key nên không thể ghi key vào file.
class BackupData {
  const BackupData({
    required this.exportedAtMs,
    this.recipes = const [],
    this.favorites = const [],
    this.pantry = const [],
    this.mealPlan = const [],
    this.shopping = const [],
    this.cookingLogs = const [],
    this.skillProgress = const [],
    this.familyProfile,
    this.aiModel,
    this.statsSettings,
  });

  /// 2 = thêm `skillProgress` (Phase 3). Bộ đọc nhận cả 1 (không có tiến độ học).
  static const int formatVersion = 2;
  static const Set<int> readableVersions = {1, 2};
  static const int maxBytes = 20 * 1024 * 1024;

  final int exportedAtMs;

  /// Chỉ món `ai_saved` + `user_custom` (món có sẵn nằm trong app).
  final List<Recipe> recipes;

  /// Id mọi món đang yêu thích (kể cả món có sẵn).
  final List<String> favorites;
  final List<PantryItem> pantry;
  final List<MealPlanEntry> mealPlan;
  final List<ShoppingItem> shopping;
  final List<BackupLog> cookingLogs;
  final List<SkillProgress> skillProgress;
  final FamilyProfile? familyProfile;
  final String? aiModel;

  /// Giá ước tính tiết kiệm (Phase 3); null khi file cũ không có (tuỳ chọn khi đọc).
  final StatsSettings? statsSettings;

  /// Báo lỗi nếu file lớn hơn [maxBytes] (kiểm trước khi đọc nội dung).
  static void checkSize(int bytes) {
    if (bytes > maxBytes) {
      throw const BackupFormatException(
        'File sao lưu quá lớn (tối đa 20 MB). Hãy chọn đúng file sao lưu của Bếp Nhà AI.',
      );
    }
  }

  String encode() => jsonEncode({
    'formatVersion': formatVersion,
    'exportedAtMs': exportedAtMs,
    'recipes': [for (final r in recipes) r.toJson()],
    'favorites': favorites,
    'pantry': [
      for (final p in pantry) (p.copyWith(notificationId: null).toRow()),
    ],
    'mealPlan': [for (final e in mealPlan) e.toRow()],
    'shopping': [for (final s in shopping) s.toRow()],
    'cookingLogs': [for (final l in cookingLogs) l.toJson()],
    'skillProgress': [for (final p in skillProgress) p.toJson()],
    'familyProfile': ?familyProfile?.toJson(),
    'aiModel': ?aiModel,
    'statsSettings': ?statsSettings?.toJson(),
  });

  /// Đọc + kiểm tra file sao lưu. Mọi lỗi đều là [BackupFormatException] tiếng Việt;
  /// chưa ghi gì vào DB.
  static BackupData decode(String raw) {
    checkSize(raw.length);
    final Object? json;
    try {
      json = jsonDecode(raw);
    } on FormatException {
      throw const BackupFormatException(
        'File này không đọc được (không phải JSON hợp lệ). '
        'Hãy chọn file sao lưu bepnha-backup-….json.',
      );
    }
    if (json is! Map) {
      throw const BackupFormatException(
        'File này không phải file sao lưu của Bếp Nhà AI.',
      );
    }
    final version = json['formatVersion'];
    if (version is! int) {
      throw const BackupFormatException(
        'File này không phải file sao lưu của Bếp Nhà AI (thiếu formatVersion).',
      );
    }
    if (!readableVersions.contains(version)) {
      throw BackupFormatException(
        'File sao lưu có phiên bản $version, app chỉ đọc được phiên bản '
        '1 và $formatVersion. Hãy cập nhật app rồi thử lại.',
      );
    }
    final exported = json['exportedAtMs'];
    return BackupData(
      exportedAtMs: exported is int ? exported : 0,
      recipes: _recipes(_list(json, 'recipes')),
      favorites: [
        for (final e in _list(json, 'favorites'))
          if (e is String && e.isNotEmpty) e,
      ],
      pantry: _rows(_list(json, 'pantry'), 'tủ lạnh', PantryItem.fromRow),
      mealPlan: _rows(
        _list(json, 'mealPlan'),
        'thực đơn',
        MealPlanEntry.fromRow,
      ),
      shopping: _rows(_list(json, 'shopping'), 'đi chợ', ShoppingItem.fromRow),
      cookingLogs: _logs(_list(json, 'cookingLogs')),
      skillProgress: _skills(_list(json, 'skillProgress')),
      familyProfile: json['familyProfile'] is Map
          ? FamilyProfile.fromJson(json['familyProfile'])
          : null,
      aiModel:
          json['aiModel'] is String &&
              (json['aiModel'] as String).trim().isNotEmpty
          ? (json['aiModel'] as String).trim()
          : null,
      statsSettings: json['statsSettings'] is Map
          ? StatsSettings.fromJson(json['statsSettings'])
          : null,
    );
  }

  static List<Object?> _list(Map<dynamic, dynamic> json, String key) {
    final v = json[key];
    if (v == null) return const [];
    if (v is! List) {
      throw BackupFormatException(
        'File sao lưu hỏng: mục "$key" không đúng định dạng.',
      );
    }
    return v;
  }

  static List<Recipe> _recipes(List<Object?> items) {
    final out = <Recipe>[];
    for (var i = 0; i < items.length; i++) {
      try {
        final r = Recipe.fromJson(items[i]);
        if (r.source != RecipeSource.builtin) out.add(r);
      } on RecipeFormatException catch (e) {
        throw BackupFormatException(
          'Món thứ ${i + 1} trong file sao lưu không hợp lệ: ${e.message}',
        );
      }
    }
    return out;
  }

  static List<T> _rows<T>(
    List<Object?> items,
    String label,
    T? Function(Map<String, Object?>) parse,
  ) {
    final out = <T>[];
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      final parsed = item is Map ? parse(item.cast<String, Object?>()) : null;
      if (parsed == null) {
        throw BackupFormatException(
          'File sao lưu hỏng: dòng thứ ${i + 1} của mục $label không hợp lệ.',
        );
      }
      out.add(parsed);
    }
    return out;
  }

  static List<SkillProgress> _skills(List<Object?> items) {
    final out = <SkillProgress>[];
    for (var i = 0; i < items.length; i++) {
      final p = SkillProgress.fromJson(items[i]);
      if (p == null) {
        throw BackupFormatException(
          'File sao lưu hỏng: dòng thứ ${i + 1} của mục tiến độ học không hợp lệ.',
        );
      }
      out.add(p);
    }
    return out;
  }

  static List<BackupLog> _logs(List<Object?> items) {
    final out = <BackupLog>[];
    for (var i = 0; i < items.length; i++) {
      final log = BackupLog.fromJson(items[i]);
      if (log == null) {
        throw BackupFormatException(
          'File sao lưu hỏng: dòng thứ ${i + 1} của mục nhật ký không hợp lệ.',
        );
      }
      out.add(log);
    }
    return out;
  }
}
