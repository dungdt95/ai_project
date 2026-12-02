import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../data/repositories/loan_repository.dart';
import '../../../data/models/loan.dart';
import '../../../services/contact_launcher.dart';
import '../../../services/reminder_scheduler.dart';
import 'contact_actions.dart';
import 'loan_detail_screen.dart';
import 'loan_labels.dart';
import 'add_loan_screen.dart';

final _loanRepo = LoanRepository();

/// Khoản vay của một người theo chiều; key là record (borrowerId, direction).
final borrowerLoansProvider =
    FutureProvider.family<List<Loan>, (int, String)>((ref, key) {
  ref.watch(dataVersionProvider);
  return _loanRepo.getAll(borrowerId: key.$1, direction: key.$2);
});

class BorrowerLoansScreen extends ConsumerWidget {
  final int borrowerId;
  final String borrowerName;
  final String direction;
  const BorrowerLoansScreen({
    super.key,
    required this.borrowerId,
    required this.borrowerName,
    this.direction = LoanDirection.lend,
  });

  /// SMS nhắc nợ: tổng còn lại của các khoản chưa trả đủ, hạn sớm nhất.
  String? _reminderBody(List<Loan> loans) {
    if (direction != LoanDirection.lend) return null;
    final open = loans.where((l) => l.status != 'paid' && l.remaining > 0).toList();
    if (open.isEmpty) return null;
    return ContactLauncher.debtReminderText(
      name: borrowerName,
      remaining: open.fold<double>(0, (s, l) => s + l.remaining),
      dueDate: open.first.expectedReturnDate, // getAll sắp theo hạn trả tăng dần
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labels = LoanLabels.of(direction);
    final asyncData = ref.watch(borrowerLoansProvider((borrowerId, direction)));
    return Scaffold(
      appBar: AppBar(
        title: Text(borrowerName),
        actions: asyncData.whenOrNull(
              data: (loans) => contactActionButtons(
                context,
                loans.isEmpty ? null : loans.first.borrower?.phone,
                smsBody: _reminderBody(loans),
              ),
            ) ??
            const [],
      ),
      body: asyncData.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) {
          debugPrint('Tải khoản vay lỗi: ${e.runtimeType}');
          return const Center(child: Text('Không tải được khoản vay'));
        },
        data: (loans) {
          if (loans.isEmpty) {
            return Center(child: Text(labels.emptyForPerson));
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
            itemCount: loans.length,
            itemBuilder: (_, i) => _LoanCard(
              loan: loans[i],
              labels: labels,
              onTap: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => LoanDetailScreen(loanId: loans[i].id!),
              )),
              onDelete: () async {
                final ok = await showConfirmDialog(context,
                    title: 'Xóa khoản vay',
                    content:
                        'Bạn chắc chắn muốn xóa khoản vay này? Các giao dịch ví liên quan cũng bị xóa.');
                if (!ok) return;
                await _loanRepo.delete(loans[i].id!);
                await ReminderScheduler.cancelLoan(loans[i].id!);
                if (context.mounted) bumpDataVersion(ref);
              },
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab_borrower_loans',
        onPressed: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) =>
              AddLoanScreen(preselectedBorrowerId: borrowerId, direction: direction),
        )),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _LoanCard extends StatelessWidget {
  final Loan loan;
  final LoanLabels labels;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  const _LoanCard(
      {required this.loan, required this.labels, required this.onTap, required this.onDelete});

  Color get _statusColor {
    switch (loan.status) {
      case 'paid': return AppColors.income;
      case 'overdue': return AppColors.expense;
      case 'partial': return Colors.orange;
      default: return AppColors.loan;
    }
  }

  String get _statusLabel {
    switch (loan.status) {
      case 'paid': return 'Đã trả đủ';
      // Quá hạn thay thế "trả một phần" trong status nên đọc số đã trả để vẫn hiện.
      case 'overdue': return loan.totalPaid > 0 ? 'Quá hạn · trả một phần' : 'Quá hạn';
      case 'partial': return 'Trả một phần';
      default: return 'Chưa trả';
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text('${labels.cardTitle} ${formatDateFromString(loan.loanDate)}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: _statusColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(_statusLabel, style: TextStyle(fontSize: 11, color: _statusColor, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Số tiền', style: TextStyle(fontSize: 11, color: muted)),
                    Text(formatCurrency(loan.amount), style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.loan)),
                  ]),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(labels.outstanding, style: TextStyle(fontSize: 11, color: muted)),
                    Text(formatCurrency(loan.remaining), style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: loan.status == 'paid' ? AppColors.income : AppColors.expense)),
                  ]),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Hạn trả: ${formatDateFromString(loan.expectedReturnDate)}',
                      style: const TextStyle(fontSize: 12)),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
                    onPressed: onDelete,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
