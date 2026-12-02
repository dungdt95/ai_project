import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/wallet.dart';
import '../constants/app_colors.dart';
import '../providers/finance_providers.dart';
import '../utils/formatters.dart';

/// Thẻ "Tổng tài sản" dùng chung cho Tổng quan và Báo cáo để hai màn luôn cùng một số.
/// Bấm vào thẻ để mở màn Ví.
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
      data: (w) {
        // Ví đã lưu trữ chỉ hiện khi còn số dư.
        final wallets =
            w.wallets.where((b) => !b.wallet.isArchived || b.balance != 0).toList();
        return Card(
          color: AppColors.primary.withValues(alpha: 0.05),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.pushNamed(context, '/wallets'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                          child: Text('Tổng tài sản',
                              style: Theme.of(context).textTheme.titleMedium)),
                      Icon(Icons.chevron_right,
                          size: 20, color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ],
                  ),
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
                  if (w.creditDebt != 0) _Row('Dư nợ tín dụng', -w.creditDebt, AppColors.expense),
                  if (w.borrowed > 0) _Row('Đang đi vay', -w.borrowed, AppColors.expense),
                  if (wallets.isNotEmpty) ...[
                    const Divider(height: 20),
                    Text('Ví',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Theme.of(context).colorScheme.onSurfaceVariant)),
                    const SizedBox(height: 4),
                    for (final b in wallets) _WalletRow(b),
                  ],
                ],
              ),
            ),
          ),
        );
      },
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

/// Một ví: ví thường hiện số dư; ví credit hiện dư nợ (+ hạn mức còn lại nếu có hạn mức).
class _WalletRow extends StatelessWidget {
  final WalletBalance item;
  const _WalletRow(this.item);

  @override
  Widget build(BuildContext context) {
    final wallet = item.wallet;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final available = item.availableCredit;
    final amountText = wallet.isCredit
        ? 'Dư nợ ${formatCurrency(item.debt)}'
        : formatCurrency(item.balance);
    final amountColor = wallet.isCredit
        ? (item.debt > 0 ? AppColors.expense : AppColors.income)
        : (item.balance < 0 ? AppColors.expense : AppColors.income);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(WalletTypes.icon(wallet.type), size: 16, color: muted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(wallet.name,
                style: const TextStyle(fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(amountText,
                  style: TextStyle(fontSize: 13, color: amountColor, fontWeight: FontWeight.w600)),
              if (available != null)
                Text('Còn ${formatCurrency(available)}',
                    style: TextStyle(fontSize: 11, color: muted)),
            ],
          ),
        ],
      ),
    );
  }
}
