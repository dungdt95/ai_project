import 'package:flutter/material.dart';
import '../constants/app_colors.dart';
import '../utils/budget_level.dart';

/// Xanh < 80%, vàng 80–99%, đỏ ≥ 100% — dùng chung cho Home và màn Ngân sách.
Color budgetLevelColor(BudgetLevel level) {
  switch (level) {
    case BudgetLevel.ok:
      return AppColors.income;
    case BudgetLevel.warning:
      return const Color(0xFFF9A825);
    case BudgetLevel.over:
      return AppColors.expense;
  }
}

class BudgetBar extends StatelessWidget {
  final double ratio;
  final BudgetLevel level;
  const BudgetBar({super.key, required this.ratio, required this.level});

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: ratio.clamp(0.0, 1.0),
          minHeight: 8,
          color: budgetLevelColor(level),
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        ),
      );
}
