import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/cooking_flow.dart';
import '../../data/providers.dart';
import '../../data/skill_providers.dart';
import '../../models/journal_entry.dart';
import '../../models/recipe.dart';
import '../journal/journal_sheet.dart';
import 'cooking_dialogs.dart';

/// Bấm "Hoàn thành": với bản nháp AI hỏi lưu trước; món đã lưu thì ghi lần nấu rồi
/// mở sheet "Ghi nhật ký" (tuỳ chọn, bỏ qua được). Trả true nếu buổi nấu đã kết thúc
/// (màn nấu nên đóng); false nếu người dùng đóng hộp thoại hoặc có lỗi (đã báo bằng [snack]).
/// Sau khi ghi log, kỹ năng có món thực hành vừa nấu tự hoàn thành; tên kỹ năng được
/// báo qua [onSkillsCompleted] để màn nấu hiện trong SnackBar.
Future<bool> finishCooking({
  required BuildContext context,
  required WidgetRef ref,
  required CookingFlow flow,
  required Recipe recipe,
  required int servings,
  required int Function() nowMs,
  required void Function(String message) snack,
  void Function(List<String> skillTitles)? onSkillsCompleted,
}) async {
  var recipeId = recipe.id;
  var logIt = true;
  if (isDraftId(recipeId)) {
    // Bản nháp AI: chỉ ghi lịch sử nấu nếu người dùng lưu món.
    final save = await askSaveDraftDialog(context);
    if (save == null || !context.mounted) return false;
    if (save) {
      try {
        recipeId = (await saveDraftRecipe(ref, recipe)).id;
      } on Object catch (e) {
        debugPrint('Không lưu được bản nháp: $e');
        snack('Không lưu được món. Hãy thử lại.');
        return false;
      }
    } else {
      logIt = false;
    }
  }
  int? logId;
  try {
    if (logIt) {
      logId = await flow.finish(recipeId: recipeId, servings: servings);
    } else {
      await flow.abandon();
    }
  } on Object catch (e) {
    debugPrint('Không ghi được lịch sử nấu: $e');
    snack('Không ghi được lịch sử nấu. Hãy thử lại.');
    return false;
  }
  if (logId != null) {
    // Lỗi lộ trình học không được làm hỏng buổi nấu đã ghi.
    try {
      final done = await ref.read(skillServiceProvider).onCooked(recipeId);
      if (done.isNotEmpty) {
        ref.read(skillRevisionProvider.notifier).bump();
        onSkillsCompleted?.call([for (final s in done) s.title]);
      }
    } on Object catch (e) {
      debugPrint('Không cập nhật được tiến độ học: $e');
    }
  }
  if (logId != null && context.mounted) {
    await showJournalSheet(
      context,
      recipeTitle: recipe.title,
      entry: JournalEntry(
        id: logId,
        recipeId: recipeId,
        cookedAtMs: nowMs(),
        servings: servings,
      ),
    );
  }
  return true;
}
