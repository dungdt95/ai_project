import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../data/models/loan.dart';
import '../../../data/repositories/loan_repository.dart';
import 'add_loan_screen.dart';
import 'borrower_loans_screen.dart';
import 'loan_labels.dart';

final _loanRepo = LoanRepository();

/// Tóm tắt theo người của một chiều ([LoanDirection]).
final borrowerSummaryProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>((ref, direction) {
  ref.watch(dataVersionProvider);
  return _loanRepo.getBorrowerSummary(direction);
});

const _directions = [LoanDirection.lend, LoanDirection.borrow];

class LoansScreen extends ConsumerStatefulWidget {
  const LoansScreen({super.key});

  @override
  ConsumerState<LoansScreen> createState() => _LoansScreenState();
}

class _LoansScreenState extends ConsumerState<LoansScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: _directions.length, vsync: this)
    ..addListener(_onTabChanged);

  void _onTabChanged() {
    // FAB phụ thuộc tab đang chọn.
    if (!_tabs.indexIsChanging) setState(() {});
  }

  @override
  void dispose() {
    _tabs.removeListener(_onTabChanged);
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final direction = _directions[_tabs.index];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Vay nợ'),
        actions: [
          IconButton(
            icon: const Icon(Icons.people_outline),
            tooltip: 'Quản lý danh sách người',
            onPressed: () => Navigator.pushNamed(context, '/borrowers'),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: [for (final d in _directions) Tab(text: LoanLabels.of(d).tab)],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [for (final d in _directions) _DirectionList(direction: d)],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab_loans',
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => AddLoanScreen(direction: direction)),
        ),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _DirectionList extends ConsumerWidget {
  final String direction;
  const _DirectionList({required this.direction});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labels = LoanLabels.of(direction);
    final asyncData = ref.watch(borrowerSummaryProvider(direction));
    return asyncData.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) {
        debugPrint('Tải danh sách vay lỗi: ${e.runtimeType}');
        return const Center(child: Text('Không tải được danh sách khoản vay'));
      },
      data: (summaries) {
        if (summaries.isEmpty) {
          return EmptyState(message: labels.empty, icon: Icons.handshake_outlined);
        }
        return RefreshIndicator(
          onRefresh: () async {
            bumpDataVersion(ref);
            await ref.read(borrowerSummaryProvider(direction).future);
          },
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
            itemCount: summaries.length,
            itemBuilder: (_, i) => _BorrowerCard(
              summary: summaries[i],
              labels: labels,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => BorrowerLoansScreen(
                    borrowerId: summaries[i]['id'] as int,
                    borrowerName: summaries[i]['name'] as String,
                    direction: direction,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BorrowerCard extends StatelessWidget {
  final Map<String, dynamic> summary;
  final LoanLabels labels;
  final VoidCallback onTap;
  const _BorrowerCard({required this.summary, required this.labels, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final outstanding = (summary['outstanding'] as num? ?? 0).toDouble();
    final totalLent = (summary['total_lent'] as num? ?? 0).toDouble();
    final totalPaid = (summary['total_paid'] as num? ?? 0).toDouble();
    final openLoans = summary['open_loans'] as int? ?? 0;
    final name = summary['name'] as String? ?? '';

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: AppColors.loanLight,
                    child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?',
                        style: const TextStyle(color: AppColors.loan, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        if (summary['phone'] != null)
                          Text(summary['phone'] as String,
                              style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(labels.outstanding,
                          style: TextStyle(
                              fontSize: 11,
                              color: Theme.of(context).colorScheme.onSurfaceVariant)),
                      Text(formatCurrency(outstanding),
                          style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.loan, fontSize: 15)),
                    ],
                  ),
                ],
              ),
              const Divider(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _InfoChip(labels.totalLoaned, formatCurrency(totalLent), Colors.orange),
                  _InfoChip(labels.totalRepaid, formatCurrency(totalPaid), AppColors.income),
                  _InfoChip('Khoản mở', '$openLoans khoản', AppColors.primary),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final String label, value;
  final Color color;
  const _InfoChip(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
        ],
      );
}
