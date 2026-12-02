import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/providers/finance_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/month_year_picker.dart';
import '../../../core/widgets/net_worth_card.dart';
import '../../../data/models/loan.dart' show LoanDirection;
import '../../../data/repositories/finance_summary_repository.dart';
import '../../../data/repositories/transaction_repository.dart';
import '../../ai/presentation/ai_insight_card.dart';
import '../../loans/presentation/loans_screen.dart';
import '../../settings/presentation/export_flow.dart';

final _txRepo = TransactionRepository();

/// Key là record (start, end) dạng yyyy-MM-dd để so sánh bằng giá trị.
final pieCategoryProvider =
    FutureProvider.family<List<Map<String, dynamic>>, (String, String)>((ref, period) {
  ref.watch(dataVersionProvider);
  return _txRepo.getCategoryTotals('expense', period.$1, period.$2);
});

final monthlyTotalsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) {
  ref.watch(dataVersionProvider);
  return _txRepo.getMonthlyTotals(12);
});

/// Tính Thứ 2 đầu tuần của ngày bất kỳ
DateTime mondayOf(DateTime d) => DateTime(d.year, d.month, d.day)
    .subtract(Duration(days: d.weekday - 1));

/// Khoảng Tuần (Thứ 2 → Chủ nhật) cho ngày bất kỳ
(String, String) weekPeriodOf(DateTime d) {
  final monday = mondayOf(d);
  final sunday = monday.add(const Duration(days: 6));
  return (toIso(monday), toIso(sunday));
}

/// Khoảng Tháng cho 1 tháng bất kỳ
(String, String) monthPeriodOf(DateTime d) {
  final start = DateTime(d.year, d.month, 1);
  final end = DateTime(d.year, d.month + 1, 0);
  return (toIso(start), toIso(end));
}

/// Label hiển thị cho tuần
String weekLabel(DateTime d) {
  final monday = mondayOf(d);
  final sunday = monday.add(const Duration(days: 6));
  return '${formatDate(monday)} → ${formatDate(sunday)}';
}

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  String _periodLabel = 'Tháng này';
  late DateTime _start, _end;

  @override
  void initState() {
    super.initState();
    _setMonth(DateTime.now());
  }

  void _setMonth(DateTime m) {
    _start = DateTime(m.year, m.month, 1);
    _end = DateTime(m.year, m.month + 1, 0);
    _periodLabel = 'T${m.month}/${m.year}';
  }

  (String, String) get _period => (toIso(_start), toIso(_end));

  @override
  Widget build(BuildContext context) {
    final summaryAsync = ref.watch(periodSummaryProvider(_period));
    final monthlyAsync = ref.watch(monthlyTotalsProvider);
    final borrowersAsync = ref.watch(borrowerSummaryProvider(LoanDirection.lend));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Báo cáo'),
        actions: [
          IconButton(
            icon: const Icon(Icons.file_download_outlined),
            tooltip: 'Xuất Excel',
            onPressed: () => startExportFlow(context),
          ),
          TextButton(
            onPressed: _pickPeriod,
            child: Text(_periodLabel, style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          bumpDataVersion(ref);
          await ref.read(periodSummaryProvider(_period).future);
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            summaryAsync.when(
              loading: () => const SizedBox(
                  height: 100, child: Center(child: CircularProgressIndicator())),
              error: (e, _) {
                debugPrint('Báo cáo lỗi: ${e.runtimeType}');
                return const Text('Không tải được số liệu thu chi');
              },
              data: (summary) => _SummaryCards(summary: summary),
            ),
            const SizedBox(height: 16),
            const NetWorthCard(),
            const SizedBox(height: 16),
            const AiInsightCard(),
            const _PieChartCard(),
            const SizedBox(height: 16),
            monthlyAsync.maybeWhen(
              data: (monthly) => _BarChartCard(monthly: monthly),
              orElse: () => const SizedBox.shrink(),
            ),
            const SizedBox(height: 16),
            borrowersAsync.maybeWhen(
              data: (borrowers) => _BorrowerRankCard(borrowers: borrowers),
              orElse: () => const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickPeriod() async {
    final picked = await showMonthYearPicker(context, _start);
    if (picked != null && mounted) setState(() => _setMonth(picked));
  }
}

class _SummaryCards extends StatelessWidget {
  final PeriodSummary summary;
  const _SummaryCards({required this.summary});

  @override
  Widget build(BuildContext context) {
    final balance = summary.balance;
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: _StatCard('Thu nhập', summary.income, AppColors.income, Icons.arrow_upward)),
            const SizedBox(width: 8),
            Expanded(child: _StatCard('Chi tiêu', summary.expense, AppColors.expense, Icons.arrow_downward)),
            const SizedBox(width: 8),
            Expanded(
              child: _StatCard('Chênh lệch', balance,
                  balance >= 0 ? AppColors.income : AppColors.expense, Icons.account_balance_wallet),
            ),
          ],
        ),
        if (summary.creditExpense > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Trong đó chi bằng tín dụng: ${formatCurrency(summary.creditExpense)}',
              style: TextStyle(
                  fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final double amount;
  final Color color;
  final IconData icon;
  const _StatCard(this.label, this.amount, this.color, this.icon);

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(height: 4),
              Text(label,
                  style: TextStyle(
                      fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(formatCurrency(amount.abs()),
                    style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 12)),
              ),
            ],
          ),
        ),
      );
}

class _PieChartCard extends ConsumerStatefulWidget {
  const _PieChartCard();

  @override
  ConsumerState<_PieChartCard> createState() => _PieChartCardState();
}

class _PieChartCardState extends ConsumerState<_PieChartCard> {
  bool _isWeek = false;
  int _touchedIndex = -1;
  // State riêng cho từng mode
  late DateTime _selectedMonth;
  late DateTime _selectedWeekDate;

  @override
  void initState() {
    super.initState();
    _selectedMonth = DateTime.now();
    _selectedWeekDate = DateTime.now();
  }

  (String, String) get _activePeriod =>
      _isWeek ? weekPeriodOf(_selectedWeekDate) : monthPeriodOf(_selectedMonth);

  String get _activeLabel => _isWeek
      ? weekLabel(_selectedWeekDate)
      : 'Tháng ${_selectedMonth.month}/${_selectedMonth.year}';

  Future<void> _pickPeriod() async {
    if (_isWeek) {
      final picked = await showDatePicker(
        context: context,
        initialDate: _selectedWeekDate,
        firstDate: DateTime(2000),
        lastDate: DateTime.now().add(const Duration(days: 30)),
        helpText: 'Chọn 1 ngày trong tuần',
      );
      if (picked != null && mounted) {
        setState(() {
          _selectedWeekDate = picked;
          _touchedIndex = -1;
        });
      }
    } else {
      final picked = await showMonthYearPicker(context, _selectedMonth);
      if (picked != null && mounted) {
        setState(() {
          _selectedMonth = picked;
          _touchedIndex = -1;
        });
      }
    }
  }

  void _shiftPeriod(int delta) {
    setState(() {
      if (_isWeek) {
        _selectedWeekDate = _selectedWeekDate.add(Duration(days: 7 * delta));
      } else {
        _selectedMonth = DateTime(
          _selectedMonth.year,
          _selectedMonth.month + delta,
          1,
        );
      }
      _touchedIndex = -1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final asyncData = ref.watch(pieCategoryProvider(_activePeriod));
    final primary = Theme.of(context).colorScheme.primary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Flexible(
                  child: Text('Chi tiêu theo danh mục',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                SegmentedButton<bool>(
                  style: SegmentedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    textStyle: const TextStyle(fontSize: 12),
                    visualDensity: VisualDensity.compact,
                  ),
                  segments: const [
                    ButtonSegment(value: false, label: Text('Tháng')),
                    ButtonSegment(value: true, label: Text('Tuần')),
                  ],
                  selected: {_isWeek},
                  onSelectionChanged: (s) => setState(() {
                    _isWeek = s.first;
                    _touchedIndex = -1;
                  }),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Selector: prev | label (tap để chọn) | next
            Container(
              decoration: BoxDecoration(
                color: primary.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left, size: 20),
                    onPressed: () => _shiftPeriod(-1),
                    visualDensity: VisualDensity.compact,
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: _pickPeriod,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              _isWeek ? Icons.date_range : Icons.calendar_month,
                              size: 16,
                              color: primary,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                _activeLabel,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right, size: 20),
                    onPressed: () => _shiftPeriod(1),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            asyncData.when(
              loading: () => const SizedBox(
                height: 200,
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) {
                debugPrint('Biểu đồ danh mục lỗi: ${e.runtimeType}');
                return const Text('Không tải được biểu đồ');
              },
              data: (categoryTotals) {
                if (categoryTotals.isEmpty) {
                  return SizedBox(
                    height: 80,
                    child: Center(
                      child: Text('Không có dữ liệu chi tiêu',
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurfaceVariant)),
                    ),
                  );
                }
                final total = categoryTotals.fold<double>(0, (s, c) => s + (c['total'] as num).toDouble());
                final sections = categoryTotals.asMap().entries.map((entry) {
                  final i = entry.key;
                  final c = entry.value;
                  final value = (c['total'] as num).toDouble();
                  final pct = value / total * 100;
                  final isTouched = i == _touchedIndex;
                  return PieChartSectionData(
                    value: value,
                    title: isTouched ? '${pct.toStringAsFixed(1)}%' : '',
                    radius: isTouched ? 60 : 50,
                    color: AppColors.categoryColors[i % AppColors.categoryColors.length],
                    titleStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                  );
                }).toList();

                return Column(
                  children: [
                    SizedBox(
                      height: 200,
                      child: PieChart(PieChartData(
                        sections: sections,
                        pieTouchData: PieTouchData(
                          touchCallback: (event, response) => setState(() {
                            _touchedIndex = response?.touchedSection?.touchedSectionIndex ?? -1;
                          }),
                        ),
                        centerSpaceRadius: 40,
                      )),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: categoryTotals.asMap().entries.map((entry) {
                        final i = entry.key;
                        final c = entry.value;
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 12, height: 12,
                              decoration: BoxDecoration(
                                color: AppColors.categoryColors[i % AppColors.categoryColors.length],
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${c['name']} (${formatCurrency((c['total'] as num).toDouble())})',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _BarChartCard extends StatelessWidget {
  final List<Map<String, dynamic>> monthly;
  const _BarChartCard({required this.monthly});

  @override
  Widget build(BuildContext context) {
    if (monthly.isEmpty) return const SizedBox.shrink();

    final groups = monthly.asMap().entries.map((entry) {
      final i = entry.key;
      final m = entry.value;
      final income = (m['income'] as num? ?? 0).toDouble();
      final expense = (m['expense'] as num? ?? 0).toDouble();
      return BarChartGroupData(x: i, barRods: [
        BarChartRodData(toY: income, color: AppColors.income, width: 8, borderRadius: BorderRadius.circular(2)),
        BarChartRodData(toY: expense, color: AppColors.expense, width: 8, borderRadius: BorderRadius.circular(2)),
      ]);
    }).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Thu/Chi theo tháng (12 tháng)', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Row(children: [
              _Legend('Thu nhập', AppColors.income),
              SizedBox(width: 12),
              _Legend('Chi tiêu', AppColors.expense),
            ]),
            const SizedBox(height: 12),
            SizedBox(
              height: 200,
              child: BarChart(BarChartData(
                barGroups: groups,
                titlesData: FlTitlesData(
                  bottomTitles: AxisTitles(sideTitles: SideTitles(
                    showTitles: true,
                    getTitlesWidget: (value, _) {
                      final i = value.toInt();
                      if (i < 0 || i >= monthly.length) return const Text('');
                      final month = monthly[i]['month'] as String? ?? '';
                      final parts = month.split('-');
                      return Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(parts.length >= 2 ? 'T${parts[1]}' : '', style: const TextStyle(fontSize: 9)),
                      );
                    },
                  )),
                  leftTitles: AxisTitles(sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 44,
                    getTitlesWidget: (value, meta) {
                      // Bỏ nhãn ở mép trên trục để không chồng chữ.
                      if (value == meta.max) return const SizedBox.shrink();
                      return Text(formatCompact(value), style: const TextStyle(fontSize: 9));
                    },
                  )),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                borderData: FlBorderData(show: false),
                gridData: const FlGridData(show: true, drawVerticalLine: false),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipItem: (group, _, __, ___) {
                      final m = monthly[group.x];
                      final parts = (m['month'] as String? ?? '').split('-');
                      final title = parts.length >= 2 ? 'T${parts[1]}/${parts[0]}' : '';
                      final income = (m['income'] as num? ?? 0).toDouble();
                      final expense = (m['expense'] as num? ?? 0).toDouble();
                      return BarTooltipItem(
                        '$title\nThu: ${formatCurrency(income)}\nChi: ${formatCurrency(expense)}',
                        const TextStyle(color: Colors.white, fontSize: 11),
                      );
                    },
                  ),
                ),
              )),
            ),
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final String label;
  final Color color;
  const _Legend(this.label, this.color);

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 12, height: 12, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 12)),
        ],
      );
}

class _BorrowerRankCard extends StatelessWidget {
  final List<Map<String, dynamic>> borrowers;
  const _BorrowerRankCard({required this.borrowers});

  @override
  Widget build(BuildContext context) {
    final sorted = borrowers.where((b) => (b['outstanding'] as num? ?? 0) > 0).toList();
    if (sorted.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Người vay đang nợ nhiều nhất', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ...sorted.asMap().entries.map((entry) {
              final i = entry.key + 1;
              final b = entry.value;
              return ListTile(
                dense: true,
                leading: CircleAvatar(radius: 14, backgroundColor: AppColors.loanLight,
                    child: Text('$i', style: const TextStyle(color: AppColors.loan, fontSize: 12, fontWeight: FontWeight.bold))),
                title: Text(b['name'] as String? ?? ''),
                trailing: Text(formatCurrency((b['outstanding'] as num? ?? 0).toDouble()),
                    style: const TextStyle(color: AppColors.loan, fontWeight: FontWeight.bold)),
              );
            }),
          ],
        ),
      ),
    );
  }
}
