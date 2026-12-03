/// Phiên nấu dở dang, để Home hiện "Tiếp tục nấu".
class CookingSession {
  const CookingSession({
    required this.recipeId,
    required this.stepIndex,
    required this.servings,
    required this.updatedAtMs,
  });

  final String recipeId;
  final int stepIndex;
  final int servings;
  final int updatedAtMs;

  Map<String, Object?> toJson() => {
    'recipeId': recipeId,
    'stepIndex': stepIndex,
    'servings': servings,
    'updatedAtMs': updatedAtMs,
  };

  /// Trả về null nếu dữ liệu hỏng thay vì ném lỗi.
  static CookingSession? tryParse(Object? json) {
    if (json is! Map) {
      return null;
    }
    final id = json['recipeId'];
    final step = json['stepIndex'];
    final servings = json['servings'];
    final at = json['updatedAtMs'];
    if (id is! String ||
        id.isEmpty ||
        step is! int ||
        servings is! int ||
        at is! int) {
      return null;
    }
    if (step < 0 || servings < 1) {
      return null;
    }
    return CookingSession(
      recipeId: id,
      stepIndex: step,
      servings: servings,
      updatedAtMs: at,
    );
  }
}
