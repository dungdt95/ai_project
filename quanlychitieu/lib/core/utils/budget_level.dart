/// Mức dùng ngân sách: < 80% ổn, 80–99% cảnh báo, ≥ 100% vượt.
enum BudgetLevel { ok, warning, over }

const double kBudgetWarningRatio = 0.8;

/// Tỷ lệ đã dùng; hạn mức ≤ 0 coi như chưa đặt hạn mức hợp lệ nên trả 0 (không chia cho 0).
double budgetRatio(double spent, double limit) => limit <= 0 ? 0 : spent / limit;

BudgetLevel budgetLevel(double spent, double limit) {
  if (limit <= 0) return BudgetLevel.ok;
  final ratio = spent / limit;
  if (ratio >= 1) return BudgetLevel.over;
  if (ratio >= kBudgetWarningRatio) return BudgetLevel.warning;
  return BudgetLevel.ok;
}

/// Mức mới mà việc chi từ [before] lên [after] **vừa vượt qua**, hoặc null nếu không qua
/// ngưỡng nào. Qua cả hai ngưỡng cùng lúc thì báo mức 100%.
BudgetLevel? crossedLevel(double before, double after, double limit) {
  final from = budgetLevel(before, limit);
  final to = budgetLevel(after, limit);
  return to.index > from.index ? to : null;
}
