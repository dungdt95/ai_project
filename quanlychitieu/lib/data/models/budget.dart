import '../../core/utils/budget_level.dart';
import '../../core/utils/formatters.dart';

/// Ngân sách chi hằng tháng; [categoryId] null = tổng chi tiêu cả tháng.
class Budget {
  final int? id;
  final int? categoryId;
  final double amount;
  final String updatedAt;

  const Budget({this.id, this.categoryId, required this.amount, required this.updatedAt});

  factory Budget.fromMap(Map<String, dynamic> m) => Budget(
        id: m['id'] as int?,
        categoryId: m['category_id'] as int?,
        amount: (m['amount'] as num).toDouble(),
        updatedAt: m['updated_at'] as String? ?? '',
      );
}

/// Ngân sách kèm mức đã dùng trong một tháng.
class BudgetStatus {
  final Budget budget;
  final String? categoryName; // null với ngân sách tổng
  final String? categoryIcon;
  final String? categoryColor;
  final double spent;

  const BudgetStatus({
    required this.budget,
    this.categoryName,
    this.categoryIcon,
    this.categoryColor,
    required this.spent,
  });

  bool get isTotal => budget.categoryId == null;
  String get title => categoryName ?? 'Tổng chi tiêu tháng';
  double get ratio => budgetRatio(spent, budget.amount);
  BudgetLevel get level => budgetLevel(spent, budget.amount);
}

/// Cảnh báo sau khi lưu một khoản chi vừa làm ngân sách vượt qua ngưỡng 80% / 100%.
class BudgetAlert {
  final BudgetStatus status;
  final BudgetLevel level;
  const BudgetAlert(this.status, this.level);

  String get message {
    final percent = (status.ratio * 100).floor();
    final detail = '${formatCompact(status.spent)}/${formatCompact(status.budget.amount)}';
    return level == BudgetLevel.over
        ? 'Đã vượt ngân sách "${status.title}": $percent% ($detail)'
        : 'Sắp hết ngân sách "${status.title}": $percent% ($detail)';
  }
}
