import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/constants.dart';
import '../../models/expense.dart';
import '../../providers/app_state.dart';
import '../../utils/finance_calc.dart';
import '../../utils/format_utils.dart';
import '../../widgets/location_selector.dart';
import '../locations/location_form_screen.dart';
import 'expense_form_screen.dart';

/// Chi phí của địa điểm hiện tại theo tháng. Mở từ màn Báo cáo.
class ExpensesScreen extends StatefulWidget {
  final int? initialMonth;
  final int? initialYear;
  const ExpensesScreen({super.key, this.initialMonth, this.initialYear});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  late int _month;
  late int _year;
  List<Expense> _items = [];
  String? _loadedKey;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = widget.initialMonth ?? now.month;
    _year = widget.initialYear ?? now.year;
  }

  String _keyOf(AppState app) =>
      '${app.currentLocationId}_${app.dataVersion}_${_month}_$_year';

  Future<void> _load() async {
    final app = context.read<AppState>();
    _loadedKey = _keyOf(app);
    if (app.currentLocationId == -1) return;
    final list = await app.expenseRepo
        .listByLocationMonth(app.currentLocationId, _month, _year);
    if (mounted) setState(() => _items = list);
  }

  void _shift(int delta) {
    var m = _month + delta;
    var y = _year;
    if (m == 0) {
      m = 12;
      y--;
    } else if (m == 13) {
      m = 1;
      y++;
    }
    setState(() {
      _month = m;
      _year = y;
    });
  }

  Future<void> _openForm([Expense? e]) async {
    final app = context.read<AppState>();
    if (app.currentLocationId == -1) return;
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => ExpenseFormScreen(
            locationId: app.currentLocationId,
            month: _month,
            year: _year,
            expense: e)));
    if (changed == true && mounted) {
      // Báo cáo và các tab khác tự tải lại.
      context.read<AppState>().notifyDataChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (_loadedKey != _keyOf(app)) {
      _loadedKey = _keyOf(app);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
    final total = totalExpense(_items);
    final byCat = totalByCategory(_items);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chi phí'),
        actions: [
          LocationSelector(
            locations: app.locations,
            currentLocationId: app.currentLocationId,
            onChanged: (id) => context.read<AppState>().switchLocation(id),
            onAddNew: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const LocationFormScreen(),
            )),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add),
        label: const Text('Thêm chi phí'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                  tooltip: 'Tháng trước',
                  onPressed: () => _shift(-1),
                  icon: const Icon(Icons.chevron_left)),
              Text(FormatUtils.monthName(_month, _year),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
              IconButton(
                  tooltip: 'Tháng sau',
                  onPressed: () => _shift(1),
                  icon: const Icon(Icons.chevron_right)),
            ],
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(app.currentLocation?.name ?? '—',
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.textSecondary)),
                  const Text('Tổng chi tháng',
                      style: TextStyle(color: AppColors.textSecondary)),
                  Text('${FormatUtils.money(total)}đ',
                      style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: Colors.deepOrange)),
                  if (byCat.isNotEmpty) ...[
                    const Divider(height: 20),
                    for (final c in ExpenseCategory.all)
                      if (byCat.containsKey(c))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            children: [
                              Expanded(child: Text(ExpenseCategory.label(c))),
                              Text('${FormatUtils.money(byCat[c])}đ'),
                            ],
                          ),
                        ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (_items.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                  child: Text('Tháng này chưa có khoản chi nào.',
                      style: TextStyle(color: AppColors.textSecondary))),
            ),
          for (final e in _items)
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.deepOrange.withValues(alpha: 0.12),
                  child: Icon(
                      e.receiptImagePath != null
                          ? Icons.receipt_long
                          : Icons.payments_outlined,
                      color: Colors.deepOrange),
                ),
                title: Text(e.title),
                subtitle: Text([
                  e.categoryLabel,
                  if (e.expenseDate != null) FormatUtils.date(e.expenseDate),
                  if (e.meterUsed != null)
                    '${e.meterUsed} ${e.category == ExpenseCategory.waterTotal ? 'm³' : 'kWh'}',
                ].join(' • ')),
                trailing: Text('${FormatUtils.money(e.amount)}đ',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                onTap: () => _openForm(e),
              ),
            ),
        ],
      ),
    );
  }
}
