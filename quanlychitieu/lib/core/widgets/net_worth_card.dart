import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../constants/app_colors.dart';
import '../providers/finance_providers.dart';
import '../utils/formatters.dart';

/// Thẻ "Tổng tài sản" dùng chung cho Tổng quan và Báo cáo để hai màn luôn cùng một số.
class NetWorthCard extends ConsumerWidget {
  const NetWorthCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncWorth = ref.watch(netWorthProvider);
    return asyncWorth.when(
      loading: () => const Card(
        child: SizedBox(height: 140, child: Center(child: CircularProgressIndicator())),
      ),
      error: (e, _) => const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('Không tải được tổng tài sản'),
        ),
      ),
      data: (w) => Card(
        color: AppColors.primary.withValues(alpha: 0.05),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Tổng tài sản', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  formatCurrency(w.total),
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.primary),
                ),
              ),
              const Divider(height: 20),
              _Row('Tiền mặt/TK', w.cash, AppColors.income),
              _Row('Tiền gửi ngân hàng', w.deposits, AppColors.deposit),
              _Row('Đang cho vay', w.lent, AppColors.loan),
              if (w.creditDebt > 0) _Row('Dư nợ tín dụng', -w.creditDebt, AppColors.expense),
              if (w.borrowed > 0) _Row('Đang đi vay', -w.borrowed, AppColors.expense),
            ],
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final String label;
  final double amount;
  final Color color;
  const _Row(this.label, this.amount, this.color);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: Text(label, style: const TextStyle(fontSize: 13))),
            const SizedBox(width: 8),
            Text(formatCurrency(amount),
                style: TextStyle(fontSize: 13, color: color, fontWeight: FontWeight.w600)),
          ],
        ),
      );
}
