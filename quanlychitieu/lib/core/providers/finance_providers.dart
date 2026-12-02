import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/repositories/finance_summary_repository.dart';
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
