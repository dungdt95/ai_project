import 'recipe_enums.dart';

/// Hồ sơ khẩu vị gia đình (PLAN §3.5), gắn vào mọi prompt AI.
class FamilyProfile {
  const FamilyProfile({
    this.defaultServings = 4,
    this.region = RecipeRegion.chung,
    this.allergies = const [],
    this.dislikes = const [],
    this.hasKids = false,
    this.hasElderly = false,
    this.dietNote = '',
  });

  static const int minServings = 1;
  static const int maxServings = 12;

  final int defaultServings;
  final RecipeRegion region;
  final List<String> allergies;
  final List<String> dislikes;
  final bool hasKids;
  final bool hasElderly;
  final String dietNote;

  /// Nguyên liệu cấm trong prompt: dị ứng + không ăn (không trùng lặp).
  List<String> get forbiddenIngredients {
    final seen = <String>{};
    return [
      for (final s in [...allergies, ...dislikes])
        if (s.trim().isNotEmpty && seen.add(s.trim().toLowerCase())) s.trim(),
    ];
  }

  FamilyProfile copyWith({
    int? defaultServings,
    RecipeRegion? region,
    List<String>? allergies,
    List<String>? dislikes,
    bool? hasKids,
    bool? hasElderly,
    String? dietNote,
  }) => FamilyProfile(
    defaultServings: defaultServings ?? this.defaultServings,
    region: region ?? this.region,
    allergies: allergies ?? this.allergies,
    dislikes: dislikes ?? this.dislikes,
    hasKids: hasKids ?? this.hasKids,
    hasElderly: hasElderly ?? this.hasElderly,
    dietNote: dietNote ?? this.dietNote,
  );

  Map<String, Object?> toJson() => {
    'defaultServings': defaultServings,
    'region': region.code,
    'allergies': allergies,
    'dislikes': dislikes,
    'hasKids': hasKids,
    'hasElderly': hasElderly,
    'dietNote': dietNote,
  };

  /// Chịu được dữ liệu hỏng: trường sai kiểu quay về mặc định, không ném lỗi.
  factory FamilyProfile.fromJson(Object? json) {
    if (json is! Map) return const FamilyProfile();
    final servings = json['defaultServings'];
    return FamilyProfile(
      defaultServings: servings is num && servings.isFinite
          ? servings.round().clamp(minServings, maxServings)
          : 4,
      region: RecipeRegionX.parse(json['region']) ?? RecipeRegion.chung,
      allergies: _strings(json['allergies']),
      dislikes: _strings(json['dislikes']),
      hasKids: json['hasKids'] == true,
      hasElderly: json['hasElderly'] == true,
      dietNote: json['dietNote'] is String
          ? (json['dietNote'] as String).trim()
          : '',
    );
  }

  static List<String> _strings(Object? v) {
    if (v is! List) return const [];
    final seen = <String>{};
    return [
      for (final e in v)
        if (e is String && e.trim().isNotEmpty && seen.add(e.trim())) e.trim(),
    ];
  }
}
