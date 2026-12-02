import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/finance_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/budget_bar.dart';
import '../../../data/models/budget.dart';

/// Thẻ "Ngân sách tháng này" ở Tổng quan: ngân sách tổng + tối đa 3 danh mục dùng nhiều nhất.
/// Ẩn hoàn toàn khi chưa đặt ngân sách.
class BudgetHomeCard extends ConsumerWidget {
  const BudgetHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final items = ref.watch(budgetStatusProvider((now.year, now.month))).valueOrNull ?? const [];
    if (items.isEmpty) return const SizedBox.shrink();

    final total = items.where((s) => s.isTotal).firstOrNull;
    final categories = items.where((s) => !s.isTotal).toList()
      ..sort((a, b) => b.ratio.compareTo(a.ratio));
    final shown = [if (total != null) total, ...categories.take(3)];

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.pushNamed(context, '/budgets'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('Ngân sách tháng này',
                          style: Theme.of(context).textTheme.titleMedium),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
                for (final s in shown) _Row(s),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final BudgetStatus status;
  const _Row(this.status);

  @override
  Widget build(BuildContext context) {
    final color = budgetLevelColor(status.level);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(status.title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              ),
              Text('${(status.ratio * 100).floor()}%',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: color)),
            ],
          ),
          const SizedBox(height: 4),
          BudgetBar(ratio: status.ratio, level: status.level),
          const SizedBox(height: 2),
          Text(
            '${formatCompact(status.spent)} / ${formatCompact(status.budget.amount)}',
            style: TextStyle(
                fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
