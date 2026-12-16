import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/providers/finance_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/icon_map.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../core/widgets/net_worth_card.dart';
import '../../../data/models/bank_deposit.dart';
import '../../../data/models/loan.dart';
import '../../../data/models/transaction.dart';
import '../../../data/models/transaction_filter.dart';
import '../../../data/repositories/deposit_repository.dart';
import '../../../data/repositories/finance_summary_repository.dart';
import '../../../data/repositories/loan_repository.dart';
import '../../../data/repositories/transaction_repository.dart';
import '../../budgets/presentation/budget_home_card.dart';
import '../../recurring/presentation/recurring_due_screen.dart';
import '../../transactions/presentation/add_transaction_screen.dart';
import '../../transactions/presentation/linked_tx_info.dart';
import '../../transactions/presentation/quick_input_sheet.dart';

final _txRepo = TransactionRepository();
final _depRepo = DepositRepository();
final _loanRepo = LoanRepository();
final _summaryRepo = FinanceSummaryRepository();

class HomeData {
  final PeriodSummary current;
  final PeriodSummary previous;
  final List<Transaction> recentTx;
  final List<BankDeposit> upcomingDeposits;
  final List<Loan> upcomingLoans;
  const HomeData({
    required this.current,
    required this.previous,
    required this.recentTx,
    required this.upcomingDeposits,
    required this.upcomingLoans,
  });
}

final homeSummaryProvider = FutureProvider<HomeData>((ref) async {
  ref.watch(dataVersionProvider);
  final now = DateTime.now();
  final start = '${now.year}-${now.month.toString().padLeft(2, '0')}-01';
  final end = toIso(now);

  final prevMonth = DateTime(now.year, now.month - 1);
  final prevStart = '${prevMonth.year}-${prevMonth.month.toString().padLeft(2, '0')}-01';
  final prevEnd = toIso(DateTime(now.year, now.month, 0));

  final current = await _summaryRepo.periodSummary(start, end);
  final previous = await _summaryRepo.periodSummary(prevStart, prevEnd);
  final upcomingDeposits = await _depRepo.getUpcoming(7);
  final loans = await _loanRepo.getAll();
  final recent = await _txRepo.getAll(TransactionFilter(startDate: start, endDate: end));

  final upcomingLoans = loans.where((l) {
    final days = daysUntil(l.expectedReturnDate);
    return l.status != 'paid' && days <= 7 && days >= 0;
  }).toList();

  return HomeData(
    current: current,
    previous: previous,
    recentTx: recent.take(5).toList(),
    upcomingDeposits: upcomingDeposits,
    upcomingLoans: upcomingLoans,
  );
});

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(homeSummaryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tổng quan'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.pushNamed(context, '/settings'),
          ),
        ],
      ),
      body: summaryAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) {
          debugPrint('Home lỗi: ${e.runtimeType}');
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Không tải được dữ liệu.'),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => bumpDataVersion(ref),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Thử lại'),
                ),
              ],
            ),
          );
        },
        data: (data) => _buildBody(context, ref, data),
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const QuickInputFab(heroTag: 'fab_quick_home'),
          const SizedBox(height: 12),
          FloatingActionButton(
            heroTag: 'fab_home',
            tooltip: 'Thêm giao dịch',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AddTransactionScreen()),
            ),
            child: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, WidgetRef ref, HomeData data) {
    return RefreshIndicator(
      onRefresh: () async {
        bumpDataVersion(ref);
        await ref.read(homeSummaryProvider.future);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), // chừa chỗ cho nút nổi
        children: [
          _SummaryCard(current: data.current, previous: data.previous),
          const SizedBox(height: 12),
          const NetWorthCard(),
          const _PendingBankTxBanner(),
          const _RecurringDueBanner(),
          const BudgetHomeCard(),
          if (data.upcomingDeposits.isNotEmpty) ...[
            const SizedBox(height: 12),
            const _SectionTitle('Sổ sắp đáo hạn', Icons.warning_amber, Colors.orange),
            ...data.upcomingDeposits.map((d) => _DepositAlertTile(d)),
          ],
          if (data.upcomingLoans.isNotEmpty) ...[
            const SizedBox(height: 12),
            const _SectionTitle('Khoản vay sắp đến hạn', Icons.access_time, Colors.red),
            ...data.upcomingLoans.map((l) => _LoanAlertTile(l)),
          ],
          const SizedBox(height: 12),
          const _SectionTitle('Giao dịch gần đây', Icons.history, Colors.grey),
          if (data.recentTx.isEmpty)
            const Padding(padding: EdgeInsets.all(16), child: Center(child: Text('Chưa có giao dịch')))
          else
            ...data.recentTx.map((t) => _RecentTxTile(t)),
        ],
      ),
    );
  }
}

/// Banner "Có N giao dịch ngân hàng chờ xác nhận"; ẩn khi không có giao dịch nào.
class _PendingBankTxBanner extends ConsumerWidget {
  const _PendingBankTxBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(pendingBankTxCountProvider).valueOrNull ?? 0;
    if (count == 0) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        color: scheme.primaryContainer,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: Icon(
            Icons.notifications_active_outlined,
            color: scheme.onPrimaryContainer,
          ),
          title: Text(
            'Có $count giao dịch ngân hàng chờ xác nhận',
            style: TextStyle(
              color: scheme.onPrimaryContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Text(
            'Bấm để kiểm tra và đồng ý thêm chi tiêu',
            style: TextStyle(
              color: scheme.onPrimaryContainer.withValues(alpha: 0.8),
            ),
          ),
          trailing: Icon(Icons.chevron_right, color: scheme.onPrimaryContainer),
          onTap: () => Navigator.pushNamed(context, '/pending-bank-tx'),
        ),
      ),
    );
  }
}

/// Banner "Có N khoản định kỳ đến hạn" cho các mẫu thủ công; ẩn khi không có kỳ nào.
class _RecurringDueBanner extends ConsumerWidget {
  const _RecurringDueBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(pendingRecurringProvider).valueOrNull?.length ?? 0;
    if (count == 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        color: AppColors.loanLight,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: const Icon(Icons.event_repeat, color: AppColors.loan),
          title: Text('Có $count khoản định kỳ đến hạn',
              style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w600)),
          subtitle: const Text('Bấm để tạo giao dịch hoặc bỏ qua',
              style: TextStyle(color: Colors.black54)),
          trailing: const Icon(Icons.chevron_right, color: Colors.black54),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const RecurringDueScreen()),
          ),
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final PeriodSummary current;
  final PeriodSummary previous;
  const _SummaryCard({required this.current, required this.previous});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final balance = current.balance;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tháng ${now.month}/${now.year}', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _StatItem('Thu nhập', current.income, AppColors.income)),
                Expanded(child: _StatItem('Chi tiêu', current.expense, AppColors.expense)),
                Expanded(
                  child: _StatItem('Chênh lệch', balance,
                      balance >= 0 ? AppColors.income : AppColors.expense),
                ),
              ],
            ),
            if (current.creditExpense > 0) ...[
              const Divider(height: 20),
              Row(
                children: [
                  const Icon(Icons.credit_card, size: 16, color: AppColors.loan),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text('Trong đó chi bằng tín dụng',
                        style: TextStyle(fontSize: 13, color: muted)),
                  ),
                  Text(formatCurrency(current.creditExpense),
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.loan)),
                ],
              ),
            ],
            if (previous.balance != 0) ...[
              const SizedBox(height: 8),
              Text(
                'So tháng trước: ${percentChange(balance, previous.balance)}',
                style: TextStyle(fontSize: 12, color: muted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final String label;
  final double amount;
  final Color color;
  const _StatItem(this.label, this.amount, this.color);

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(formatCurrency(amount.abs()),
                style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 13)),
          ),
        ],
      );
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  const _SectionTitle(this.title, this.icon, this.color);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 6),
            Text(title, style: TextStyle(fontWeight: FontWeight.w600, color: color)),
          ],
        ),
      );
}

class _DepositAlertTile extends StatelessWidget {
  final BankDeposit deposit;
  const _DepositAlertTile(this.deposit);

  @override
  Widget build(BuildContext context) {
    final days = daysUntil(deposit.dueDate);
    return Card(
      color: AppColors.depositLight,
      child: ListTile(
        dense: true,
        leading: const Icon(Icons.account_balance, color: AppColors.deposit),
        title: Text(deposit.bank?.name ?? 'Ngân hàng',
            style: const TextStyle(color: Colors.black87)),
        subtitle: Text('Đáo hạn: ${formatDateFromString(deposit.dueDate)}',
            style: const TextStyle(color: Colors.black54)),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(formatCurrency(deposit.amount),
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 13, color: Colors.black87)),
            Text(days == 0 ? 'Hôm nay' : 'Còn $days ngày',
                style: const TextStyle(color: Colors.orange, fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

class _LoanAlertTile extends StatelessWidget {
  final Loan loan;
  const _LoanAlertTile(this.loan);

  @override
  Widget build(BuildContext context) {
    final days = daysUntil(loan.expectedReturnDate);
    return Card(
      color: AppColors.loanLight,
      child: ListTile(
        dense: true,
        leading: Icon(loan.isBorrow ? Icons.call_made : Icons.person_outline, color: AppColors.loan),
        title: Text(loan.borrower?.name ?? '', style: const TextStyle(color: Colors.black87)),
        subtitle: Text(
            '${loan.isBorrow ? 'Mình phải trả' : 'Hẹn trả mình'}: ${formatDateFromString(loan.expectedReturnDate)}',
            style: const TextStyle(color: Colors.black54)),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(formatCurrency(loan.remaining),
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.loan)),
            Text(days == 0 ? 'Hôm nay' : 'Còn $days ngày',
                style: const TextStyle(color: Colors.red, fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

class _RecentTxTile extends StatelessWidget {
  final Transaction tx;
  const _RecentTxTile(this.tx);

  @override
  Widget build(BuildContext context) {
    final isExpense = tx.type == 'expense';
    final color = colorFromHex(tx.category?.color);
    return ListTile(
      dense: true,
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.15),
        child: Icon(iconFromString(tx.category?.icon), size: 18, color: color),
      ),
      title: Text(tx.category?.name ?? '', style: const TextStyle(fontSize: 14)),
      subtitle: Text(formatDateFromString(tx.date), style: const TextStyle(fontSize: 12)),
      // Chuyển tiền không phải thu hay chi nên hiện số tiền trung tính.
      trailing: tx.isTransfer
          ? Text(formatCurrency(tx.amount),
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.primary))
          : AmountText(amount: tx.amount, isExpense: isExpense),
      onTap: () => tx.isLinked
          ? showLinkedTxInfo(context, tx)
          : Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => AddTransactionScreen(transaction: tx)),
            ),
    );
  }
}
