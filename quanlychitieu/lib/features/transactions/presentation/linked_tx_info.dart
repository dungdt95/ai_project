import 'package:flutter/material.dart';
import '../../../data/models/transaction.dart';
import '../../../data/repositories/loan_repository.dart';
import '../../deposits/presentation/deposits_screen.dart';
import '../../loans/presentation/loan_detail_screen.dart';

/// Giao dịch sinh ra từ sổ tiết kiệm / khoản vay không sửa hay xóa trực tiếp: báo lý do và
/// cho mở nơi quản lý nó.
Future<void> showLinkedTxInfo(BuildContext context, Transaction tx) async {
  final isDeposit = TxRef.isDeposit(tx.refType);
  final source = isDeposit ? 'sổ tiết kiệm' : 'khoản vay';
  final open = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Giao dịch liên kết'),
      content: Text(
          'Giao dịch này được tạo từ $source nên không sửa hoặc xóa trực tiếp. '
          'Hãy chỉnh hoặc xóa ở $source tương ứng.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Đóng')),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(isDeposit ? 'Mở sổ tiết kiệm' : 'Mở khoản vay'),
        ),
      ],
    ),
  );
  if (open != true || !context.mounted) return;
  if (isDeposit) {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const DepositsScreen()));
    return;
  }
  final loanId = tx.refId == null ? null : await LoanRepository().loanIdForRef(tx.refType!, tx.refId!);
  if (!context.mounted) return;
  if (loanId == null) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Không tìm thấy khoản vay')));
    return;
  }
  await Navigator.push(
      context, MaterialPageRoute(builder: (_) => LoanDetailScreen(loanId: loanId)));
}
