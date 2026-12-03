import 'cooking_session_repository.dart';
import 'recipe_repository.dart';

/// Lưu phiên nấu khi đổi bước và kết thúc buổi nấu (ghi log + xoá phiên).
class CookingFlow {
  CookingFlow(this._sessions, this._recipes);

  final CookingSessionRepository _sessions;
  final RecipeRepository _recipes;

  Future<void> saveStep({
    required String recipeId,
    required int stepIndex,
    required int servings,
  }) => _sessions.save(
    recipeId: recipeId,
    stepIndex: stepIndex,
    servings: servings,
  );

  /// Kết thúc không ghi lịch sử (bản nháp AI không được lưu): chỉ xoá phiên.
  Future<void> abandon() => _sessions.clear();

  /// Hoàn thành: ghi `cooking_logs` rồi xoá phiên.
  /// Trả id bản ghi nhật ký vừa tạo.
  Future<int> finish({required String recipeId, required int servings}) async {
    final logId = await _recipes.logCooked(
      recipeId: recipeId,
      servings: servings,
    );
    await _sessions.clear();
    return logId;
  }
}
