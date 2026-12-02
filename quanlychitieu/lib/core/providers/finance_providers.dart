import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/wallet.dart';
import '../../data/repositories/finance_summary_repository.dart';
import '../../data/repositories/wallet_repository.dart';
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
