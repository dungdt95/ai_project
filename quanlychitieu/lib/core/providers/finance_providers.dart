import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/budget.dart';
import '../../data/models/pending_bank_transaction.dart';
import '../../data/models/recurring_transaction.dart';
import '../../data/models/wallet.dart';
import '../../data/repositories/budget_repository.dart';
import '../../data/repositories/finance_summary_repository.dart';
import '../../data/repositories/pending_bank_tx_repository.dart';
import '../../data/repositories/recurring_repository.dart';
import '../../data/repositories/wallet_repository.dart';
import '../../services/bank_capture/bank_capture_service.dart';
import '../../services/recurring_service.dart';
import 'data_version_provider.dart';

final _summaryRepo = FinanceSummaryRepository();

final netWorthProvider = FutureProvider<NetWorth>((ref) {
  ref.watch(dataVersionProvider);
  return _summaryRepo.netWorth();
});

/// Key là record (start, end) dạng yyyy-MM-dd để so sánh bằng giá trị.
final periodSummaryProvider =
    FutureProvider.family<PeriodSummary, (String, String)>((ref, period) {
  ref.watch(dataVersionProvider);
  return _summaryRepo.periodSummary(period.$1, period.$2);
});

final _walletRepo = WalletRepository();

/// Mọi ví (kể cả đã lưu trữ), kèm số dư hiện tại.
final walletBalancesProvider = FutureProvider<List<WalletBalance>>((ref) {
  ref.watch(dataVersionProvider);
  return _walletRepo.balances();
});

/// Mọi ví (kể cả đã lưu trữ) theo thứ tự hiển thị — dùng cho picker/bộ lọc.
final walletsProvider = FutureProvider<List<Wallet>>((ref) {
  ref.watch(dataVersionProvider);
  return _walletRepo.getAll();
});

final _budgetRepo = BudgetRepository();

/// Ngân sách kèm mức dùng của tháng; key là (năm, tháng).
final budgetStatusProvider =
    FutureProvider.family<List<BudgetStatus>, (int, int)>((ref, ym) {
  ref.watch(dataVersionProvider);
  return _budgetRepo.statusForMonth(ym.$1, ym.$2);
});

final _recurringRepo = RecurringRepository();
final recurringService = RecurringService();

final recurringListProvider = FutureProvider<List<RecurringTransaction>>((ref) {
  ref.watch(dataVersionProvider);
  return _recurringRepo.getAll();
});

/// Các kỳ định kỳ thủ công đã đến hạn, chờ xác nhận.
final pendingRecurringProvider = FutureProvider<List<DueOccurrence>>((ref) {
  ref.watch(dataVersionProvider);
  return recurringService.pendingManual(DateTime.now());
});

final _pendingBankTxRepo = PendingBankTxRepository();
final bankCaptureService = BankCaptureService();

final bankCaptureServiceProvider = Provider<BankCaptureService>((ref) {
  return bankCaptureService;
});

/// Danh sách giao dịch ngân hàng đang chờ người dùng xác nhận thêm.
final pendingBankTxProvider =
    FutureProvider<List<PendingBankTransaction>>((ref) {
  ref.watch(dataVersionProvider);
  return _pendingBankTxRepo.getPending();
});

/// Số lượng giao dịch ngân hàng đang chờ xác nhận.
final pendingBankTxCountProvider = FutureProvider<int>((ref) {
  ref.watch(dataVersionProvider);
  return _pendingBankTxRepo.countPending();
});
