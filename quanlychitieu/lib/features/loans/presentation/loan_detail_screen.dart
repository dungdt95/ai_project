import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../data/models/loan.dart';
import '../../../data/models/loan_payment.dart';
import '../../../data/repositories/loan_repository.dart';
import '../../../services/reminder_scheduler.dart';
import 'add_loan_screen.dart';

final _loanRepo = LoanRepository();

final loanDetailProvider = FutureProvider.family<Loan?, int>((ref, id) {
  ref.watch(dataVersionProvider);
  return _loanRepo.getById(id);
});

class LoanDetailScreen extends ConsumerWidget {
  final int loanId;
  const LoanDetailScreen({super.key, required this.loanId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncData = ref.watch(loanDetailProvider(loanId));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chi tiết khoản vay'),
        actions: [
          asyncData.whenOrNull(
            data: (loan) => loan != null
                ? IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => AddLoanScreen(loan: loan))),
                  )
                : null,
          ) ?? const SizedBox.shrink(),
        ],
      ),
      body: asyncData.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) {
          debugPrint('Tải chi tiết khoản vay lỗi: ${e.runtimeType}');
          return const Center(child: Text('Không tải được khoản vay'));
        },
        data: (loan) => loan == null
            ? const Center(child: Text('Không tìm thấy'))
            : _LoanDetailBody(loan: loan),
      ),
    );
  }
}

class _LoanDetailBody extends ConsumerWidget {
  final Loan loan;
  const _LoanDetailBody({required this.loan});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pctPaid = loan.amount > 0 ? (loan.totalPaid / loan.amount).clamp(0.0, 1.0) : 0.0;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(loan.borrower?.name ?? '', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                _InfoRow('Số tiền cho vay', formatCurrency(loan.amount), AppColors.loan),
                _InfoRow('Đã trả', formatCurrency(loan.totalPaid), AppColors.income),
                _InfoRow('Còn nợ', formatCurrency(loan.remaining),
                    loan.remaining <= 0 ? AppColors.income : AppColors.expense),
                const SizedBox(height: 12),
                LinearProgressIndicator(
                    value: pctPaid, color: AppColors.income, backgroundColor: muted.withValues(alpha: 0.2)),
                const SizedBox(height: 4),
                Text('${(pctPaid * 100).toStringAsFixed(0)}% đã trả', style: const TextStyle(fontSize: 12)),
                const Divider(height: 20),
                _InfoRow('Ngày cho vay', formatDateFromString(loan.loanDate), muted),
                _InfoRow('Ngày dự kiến trả', formatDateFromString(loan.expectedReturnDate), muted),
                if (loan.interestRate > 0)
                  _InfoRow('Lãi suất', '${loan.interestRate}%/năm', muted),
                if (loan.note != null) _InfoRow('Ghi chú', loan.note!, muted),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Lịch sử trả nợ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            if (loan.status != 'paid')
              ElevatedButton.icon(
                onPressed: () => _showAddPayment(context, ref),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Ghi nhận trả'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (loan.payments.isEmpty)
          const Center(child: Padding(padding: EdgeInsets.all(16), child: Text('Chưa có lần trả nào')))
        else
          ...loan.payments.map((p) => _PaymentTile(payment: p, loan: loan)),
      ],
    );
  }

  Future<void> _showAddPayment(BuildContext context, WidgetRef ref) async {
    final payment = await showDialog<LoanPayment>(
      context: context,
      builder: (_) => _AddPaymentDialog(loanId: loan.id!),
    );
    if (payment == null) return;
    await _loanRepo.insertPayment(payment);
    await ReminderScheduler.syncLoan(loan.id!);
    if (context.mounted) bumpDataVersion(ref);
  }
}

class _AddPaymentDialog extends StatefulWidget {
  final int loanId;
  const _AddPaymentDialog({required this.loanId});

  @override
  State<_AddPaymentDialog> createState() => _AddPaymentDialogState();
}

class _AddPaymentDialogState extends State<_AddPaymentDialog> {
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  DateTime _paidDate = DateTime.now();

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Ghi nhận trả nợ'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _amountCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [ThousandsSeparatorFormatter()],
            decoration: const InputDecoration(labelText: 'Số tiền *', suffixText: 'đ', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: () async {
              final p = await showDatePicker(
                  context: context,
                  initialDate: _paidDate,
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2030));
              if (p != null) setState(() => _paidDate = p);
            },
            child: InputDecorator(
              decoration: const InputDecoration(labelText: 'Ngày trả', border: OutlineInputBorder()),
              child: Text(formatDate(_paidDate)),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _noteCtrl,
            decoration: const InputDecoration(labelText: 'Ghi chú', border: OutlineInputBorder()),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
        ElevatedButton(
          onPressed: () {
            final amount = parseAmount(_amountCtrl.text);
            if (amount <= 0) return;
            Navigator.pop(
              context,
              LoanPayment(
                loanId: widget.loanId,
                amount: amount,
                paidDate: toIso(_paidDate),
                note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
              ),
            );
          },
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label, value;
  final Color color;
  const _InfoRow(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(width: 12),
            Flexible(
              child: Text(value,
                  textAlign: TextAlign.end,
                  style: TextStyle(fontWeight: FontWeight.w600, color: color)),
            ),
          ],
        ),
      );
}

class _PaymentTile extends ConsumerWidget {
  final LoanPayment payment;
  final Loan loan;
  const _PaymentTile({required this.payment, required this.loan});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListTile(
        leading: const CircleAvatar(
          backgroundColor: AppColors.incomeLight,
          child: Icon(Icons.check, color: AppColors.income, size: 18),
        ),
        title: Text(formatCurrency(payment.amount), style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.income)),
        subtitle: Text(
          payment.note == null
              ? formatDateFromString(payment.paidDate)
              : '${formatDateFromString(payment.paidDate)} · ${payment.note}',
        ),
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
          tooltip: 'Xóa lần trả',
          onPressed: () async {
            final ok = await showConfirmDialog(context,
                title: 'Xóa lần trả',
                content: 'Xóa lần trả ${formatCurrency(payment.amount)} ngày ${formatDateFromString(payment.paidDate)}?');
            if (!ok) return;
            await _loanRepo.deletePayment(payment.id!, loan.id!);
            await ReminderScheduler.syncLoan(loan.id!);
            if (context.mounted) bumpDataVersion(ref);
          },
        ),
      );
}
