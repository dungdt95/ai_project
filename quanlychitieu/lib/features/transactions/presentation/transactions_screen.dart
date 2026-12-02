import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/icon_map.dart';
import '../../../core/providers/finance_providers.dart';
import '../../../core/utils/payment_method.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../core/widgets/month_year_picker.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../data/models/category.dart';
import '../../../data/models/transaction.dart';
import '../../../data/models/transaction_filter.dart';
import '../../../data/models/wallet.dart';
import '../../../data/repositories/category_repository.dart';
import '../../../data/repositories/transaction_repository.dart';
import '../../../services/ai/ai_providers.dart';
import '../../ai/presentation/receipt_scan_flow.dart';
import 'add_transaction_screen.dart';
import 'linked_tx_info.dart';
import 'quick_input_sheet.dart';
import 'transaction_filter_sheet.dart';

final _txRepo = TransactionRepository();
final _catRepo = CategoryRepository();

final transactionsProvider =
    FutureProvider.family<List<Transaction>, TransactionFilter>((ref, filter) {
  ref.watch(dataVersionProvider);
  return _txRepo.getAll(filter);
});

final categoriesByTypeProvider =
    FutureProvider.family<List<Category>, String>((ref, type) {
  ref.watch(dataVersionProvider);
  return _catRepo.getAll(type: type);
});

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  DateTime _selectedMonth = DateTime.now();

  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  bool _searching = false;
  String _keyword = '';
  // Có từ khóa + bật cờ này → bỏ giới hạn theo tháng.
  bool _allTime = false;
  // Chỉ dùng 4 trường: categoryId, walletId, minAmount, maxAmount.
  TransactionFilter _extra = const TransactionFilter();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _tabController.dispose();
    super.dispose();
  }

  bool get _hasKeyword => _keyword.isNotEmpty;
  bool get _anyTime => _hasKeyword && _allTime;
  bool get _hasExtra =>
      _extra.categoryId != null ||
      _extra.walletId != null ||
      _extra.minAmount != null ||
      _extra.maxAmount != null;

  TransactionFilter get _baseFilter => TransactionFilter(
        startDate: _anyTime
            ? null
            : '${_selectedMonth.year}-${_selectedMonth.month.toString().padLeft(2, '0')}-01',
        endDate: _anyTime
            ? null
            : toIso(DateTime(_selectedMonth.year, _selectedMonth.month + 1, 0)),
        keyword: _hasKeyword ? _keyword : null,
        categoryId: _extra.categoryId,
        walletId: _extra.walletId,
        minAmount: _extra.minAmount,
        maxAmount: _extra.maxAmount,
      );

  void _onSearchChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      setState(() => _keyword = text.trim());
    });
  }

  void _closeSearch() {
    _debounce?.cancel();
    _searchCtrl.clear();
    setState(() {
      _searching = false;
      _keyword = '';
      _allTime = false;
    });
  }

  Future<void> _openFilter() async {
    final cats = [
      ...await ref.read(categoriesByTypeProvider('expense').future),
      ...await ref.read(categoriesByTypeProvider('income').future),
    ];
    if (!mounted) return;
    final wallets = await ref.read(walletsProvider.future);
    if (!mounted) return;
    final result = await showTransactionFilterSheet(context,
        current: _extra, categories: cats, wallets: wallets);
    if (result != null && mounted) setState(() => _extra = result);
  }

  List<Widget> _activeChips(List<Category> cats, List<Wallet> wallets) {
    String? catName;
    for (final c in cats) {
      if (c.id == _extra.categoryId) catName = c.name;
    }
    String? walletName;
    for (final w in wallets) {
      if (w.id == _extra.walletId) walletName = w.name;
    }
    return [
      if (_hasKeyword)
        FilterChip(
          label: const Text('Mọi thời gian'),
          selected: _allTime,
          onSelected: (v) => setState(() => _allTime = v),
        ),
      if (_extra.categoryId != null)
        InputChip(
          label: Text(catName ?? 'Danh mục'),
          onDeleted: () =>
              setState(() => _extra = _extra.copyWith(categoryId: null)),
        ),
      if (_extra.walletId != null)
        InputChip(
          label: Text(walletName ?? 'Ví'),
          onDeleted: () =>
              setState(() => _extra = _extra.copyWith(walletId: null)),
        ),
      if (_extra.minAmount != null)
        InputChip(
          label: Text('Từ ${formatCompact(_extra.minAmount!)}'),
          onDeleted: () =>
              setState(() => _extra = _extra.copyWith(minAmount: null)),
        ),
      if (_extra.maxAmount != null)
        InputChip(
          label: Text('Đến ${formatCompact(_extra.maxAmount!)}'),
          onDeleted: () =>
              setState(() => _extra = _extra.copyWith(maxAmount: null)),
        ),
      if (_hasExtra)
        ActionChip(
          avatar: const Icon(Icons.clear_all, size: 18),
          label: const Text('Xóa lọc'),
          onPressed: () => setState(() => _extra = const TransactionFilter()),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final base = _baseFilter;
    final allCats = [
      ...?ref.watch(categoriesByTypeProvider('expense')).valueOrNull,
      ...?ref.watch(categoriesByTypeProvider('income')).valueOrNull,
    ];
    final chips = _activeChips(
        allCats, ref.watch(walletsProvider).valueOrNull ?? const []);
    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                controller: _searchCtrl,
                autofocus: true,
                onChanged: _onSearchChanged,
                // AppBar nền primary → chữ onPrimary; tắt nền ô nhập của theme (gần trắng).
                style: TextStyle(color: Theme.of(context).colorScheme.onPrimary),
                cursorColor: Theme.of(context).colorScheme.onPrimary,
                decoration: InputDecoration(
                  hintText: 'Tìm theo ghi chú hoặc danh mục',
                  hintStyle: TextStyle(
                      color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: 0.7)),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
              )
            : const Text('Giao dịch'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Chi tiêu'),
            Tab(text: 'Thu nhập'),
            Tab(text: 'Chuyển tiền')
          ],
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
        ),
        actions: [
          if (_searching)
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Đóng tìm kiếm',
              onPressed: _closeSearch,
            )
          else
            IconButton(
              icon: const Icon(Icons.search),
              tooltip: 'Tìm kiếm',
              onPressed: () => setState(() => _searching = true),
            ),
          if (!_searching && (ref.watch(aiReadyProvider).valueOrNull ?? false))
            IconButton(
              icon: const Icon(Icons.document_scanner_outlined),
              tooltip: 'Quét hóa đơn bằng AI',
              onPressed: () => startReceiptScan(context, ref),
            ),
          IconButton(
            icon: Badge(
                isLabelVisible: _hasExtra,
                smallSize: 8,
                child: const Icon(Icons.filter_list)),
            tooltip: 'Bộ lọc',
            onPressed: _openFilter,
          ),
          IconButton(
            icon: const Icon(Icons.calendar_month),
            tooltip: 'Chọn tháng',
            onPressed: _pickMonth,
          ),
          PopupMenuButton<String>(
            tooltip: 'Thêm',
            onSelected: (v) {
              if (v == 'recurring') Navigator.pushNamed(context, '/recurring');
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                  value: 'recurring', child: Text('Giao dịch định kỳ')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          _MonthHeader(month: _selectedMonth, filter: base, anyTime: _anyTime),
          if (chips.isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                itemCount: chips.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) => chips[i],
              ),
            ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _TxList(
                    filter: base.copyWith(type: 'expense'), type: 'expense'),
                _TxList(filter: base.copyWith(type: 'income'), type: 'income'),
                _TxList(
                    filter: base.copyWith(type: 'transfer'), type: 'transfer'),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const QuickInputFab(heroTag: 'fab_quick_transactions'),
          const SizedBox(height: 12),
          FloatingActionButton(
            heroTag: 'fab_transactions',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _tabController.index == 2
                    ? const AddTransactionScreen(initialType: 'transfer')
                    : const AddTransactionScreen(),
              ),
            ),
            child: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }

  Future<void> _pickMonth() async {
    final picked = await showMonthYearPicker(context, _selectedMonth);
    if (picked != null && mounted) setState(() => _selectedMonth = picked);
  }
}

// ─── Month header ────────────────────────────────────────────────────────────

class _MonthHeader extends ConsumerWidget {
  final DateTime month;
  final TransactionFilter filter;
  final bool anyTime;
  const _MonthHeader(
      {required this.month, required this.filter, required this.anyTime});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncData = ref.watch(transactionsProvider(filter));
    return asyncData.when(
      loading: () => const SizedBox(height: 44),
      error: (_, __) => const SizedBox(height: 44),
      data: (txs) {
        double income = 0, expense = 0;
        for (final t in txs) {
          if (t.type == 'income') {
            income += t.amount;
          } else if (t.type == 'expense') {
            expense += t.amount;
          }
        }
        return Container(
          color: Theme.of(context).colorScheme.primaryContainer,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                  anyTime
                      ? 'Mọi thời gian'
                      : 'Tháng ${month.month}/${month.year}',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              Row(children: [
                Text(formatCurrency(income),
                    style: const TextStyle(
                        color: AppColors.income, fontWeight: FontWeight.bold)),
                const SizedBox(width: 12),
                Text(formatCurrency(expense),
                    style: const TextStyle(
                        color: AppColors.expense, fontWeight: FontWeight.bold)),
              ]),
            ],
          ),
        );
      },
    );
  }
}

// ─── Transaction list (with category grid on top) ───────────────────────────

class _TxList extends ConsumerWidget {
  final TransactionFilter filter;
  final String type;
  const _TxList({
    required this.filter,
    required this.type,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncTx = ref.watch(transactionsProvider(filter));
    final isTransfer = type == 'transfer';
    final isExpense = type == 'expense';
    // Chuyển tiền không có danh mục để chọn.
    final asyncCats =
        isTransfer ? null : ref.watch(categoriesByTypeProvider(type));

    final color = isTransfer
        ? Theme.of(context).colorScheme.primary
        : (isExpense ? AppColors.expense : AppColors.income);
    final bgColor = isTransfer
        ? Theme.of(context).colorScheme.primaryContainer
        : (isExpense ? AppColors.expenseLight : AppColors.incomeLight);

    return asyncTx.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) {
        debugPrint('Tải giao dịch lỗi: ${e.runtimeType}');
        return const Center(child: Text('Không tải được giao dịch'));
      },
      data: (txs) {
        final grouped = <String, List<Transaction>>{};
        for (final t in txs) {
          grouped.putIfAbsent(t.date, () => []).add(t);
        }

        return RefreshIndicator(
          onRefresh: () async {
            bumpDataVersion(ref);
            await ref.read(transactionsProvider(filter).future);
          },
          child: CustomScrollView(
            slivers: [
              // ── Category icon grid ──
              SliverToBoxAdapter(
                child: asyncCats == null
                    ? const SizedBox.shrink()
                    : asyncCats.when(
                        loading: () => const SizedBox(height: 80),
                        error: (_, __) => const SizedBox.shrink(),
                        data: (cats) => _CategoryGrid(
                          categories: cats,
                          type: type,
                          isExpense: isExpense,
                          color: color,
                          bgColor: bgColor,
                        ),
                      ),
              ),
              // ── Transaction list ──
              if (txs.isEmpty)
                SliverFillRemaining(
                  child: EmptyState(
                    message: isTransfer
                        ? 'Chưa có giao dịch chuyển tiền'
                        : 'Chưa có ${isExpense ? 'chi tiêu' : 'thu nhập'}',
                    icon: isTransfer
                        ? Icons.swap_horiz
                        : (isExpense
                            ? Icons.remove_circle_outline
                            : Icons.add_circle_outline),
                  ),
                )
              else
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, i) {
                      final date = grouped.keys.elementAt(i);
                      final dayTxs = grouped[date]!;
                      final dayTotal =
                          dayTxs.fold<double>(0, (s, t) => s + t.amount);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(formatDateFromString(date),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13)),
                                Text(formatCurrency(dayTotal),
                                    style: TextStyle(
                                        color: color,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                          ...dayTxs.map((t) => _TxTile(
                                tx: t,
                                onDelete: () async {
                                  await _txRepo.delete(t.id!);
                                  if (context.mounted) bumpDataVersion(ref);
                                },
                              )),
                        ],
                      );
                    },
                    childCount: grouped.length,
                  ),
                ),
              // Padding cuối để FAB không che row cuối
              const SliverToBoxAdapter(child: SizedBox(height: 88)),
            ],
          ),
        );
      },
    );
  }
}

// ─── Category icon grid ───────────────────────────────────────────────────────

class _CategoryGrid extends StatelessWidget {
  final List<Category> categories;
  final String type;
  final bool isExpense;
  final Color color;
  final Color bgColor;

  const _CategoryGrid({
    required this.categories,
    required this.type,
    required this.isExpense,
    required this.color,
    required this.bgColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Theme.of(context).colorScheme.surface,
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            ...categories.map((cat) => _CategoryChip(
                  category: cat,
                  color: color,
                  bgColor: bgColor,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AddTransactionScreen(
                        initialType: type,
                        initialCategoryId: cat.id,
                      ),
                    ),
                  ),
                )),
            // Nút thêm danh mục mới
            _AddCategoryChip(type: type, color: color),
          ],
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  final Category category;
  final Color color;
  final Color bgColor;
  final VoidCallback onTap;

  const _CategoryChip({
    required this.category,
    required this.color,
    required this.bgColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: bgColor,
              child:
                  Icon(iconFromString(category.icon), color: color, size: 22),
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: 60,
              child: Text(
                category.name,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddCategoryChip extends ConsumerWidget {
  final String type;
  final Color color;

  const _AddCategoryChip({required this.type, required this.color});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return GestureDetector(
      onTap: () async {
        final added = await showDialog<bool>(
          context: context,
          builder: (_) => _AddCategoryDialog(type: type, color: color),
        );
        if (added == true && context.mounted) bumpDataVersion(ref);
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor:
                Theme.of(context).colorScheme.surfaceContainerHighest,
            child: Icon(Icons.add, color: muted, size: 22),
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: 60,
            child: Text(
              'Thêm mới',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: muted),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddCategoryDialog extends StatefulWidget {
  final String type;
  final Color color;
  const _AddCategoryDialog({required this.type, required this.color});

  @override
  State<_AddCategoryDialog> createState() => _AddCategoryDialogState();
}

class _AddCategoryDialogState extends State<_AddCategoryDialog> {
  static const _iconOptions = [
    'restaurant',
    'directions_car',
    'shopping_bag',
    'receipt',
    'movie',
    'local_hospital',
    'school',
    'home',
    'phone',
    'wifi',
    'sports',
    'pets',
    'flight',
    'hotel',
    'coffee',
    'fitness_center',
    'book',
    'music_note',
    'games',
    'child_care',
    'work',
    'savings',
    'attach_money',
    'payments',
    'card_giftcard',
    'trending_up',
    'redeem',
    'more_horiz',
  ];

  final _nameCtrl = TextEditingController();
  late String _selectedIcon =
      widget.type == 'expense' ? 'more_horiz' : 'payments';

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    await _catRepo.insert(Category(
      name: name,
      type: widget.type,
      icon: _selectedIcon,
      color: '#9E9E9E',
    ));
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return AlertDialog(
      title: Text(
          'Thêm danh mục ${widget.type == 'expense' ? 'chi tiêu' : 'thu nhập'}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Tên danh mục *',
                border: OutlineInputBorder(),
              ),
              autofocus: true,
            ),
            const SizedBox(height: 16),
            const Text('Chọn icon:',
                style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _iconOptions.map((iconName) {
                final isSelected = iconName == _selectedIcon;
                return GestureDetector(
                  onTap: () => setState(() => _selectedIcon = iconName),
                  child: CircleAvatar(
                    radius: 20,
                    backgroundColor: isSelected
                        ? widget.color.withValues(alpha: 0.2)
                        : Theme.of(context).colorScheme.surfaceContainerHighest,
                    child: Icon(
                      iconFromString(iconName),
                      size: 18,
                      color: isSelected ? widget.color : muted,
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        ElevatedButton(onPressed: _submit, child: const Text('Thêm')),
      ],
    );
  }
}

// ─── Transaction tile ─────────────────────────────────────────────────────────

class _TxTile extends StatelessWidget {
  final Transaction tx;
  final Future<void> Function() onDelete;
  const _TxTile({required this.tx, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurfaceVariant;
    final isTransfer = tx.isTransfer;
    final isExpense = tx.type == 'expense';
    final fg = isTransfer
        ? scheme.primary
        : (isExpense ? AppColors.expense : AppColors.income);
    final bg = isTransfer
        ? scheme.primaryContainer
        : (isExpense ? AppColors.expenseLight : AppColors.incomeLight);

    final String? place = isTransfer
        ? tx.transferLabel
        : (tx.walletName ??
            (tx.paymentMethod == null
                ? null
                : PaymentMethods.label(tx.paymentMethod)));
    return ListTile(
      // Giao dịch liên kết sổ/khoản vay: bấm để xem nguồn, không sửa/xóa trực tiếp.
      onTap: tx.isLinked ? () => showLinkedTxInfo(context, tx) : null,
      leading: CircleAvatar(
        backgroundColor: bg,
        child: Icon(iconFromString(tx.category?.icon), size: 18, color: fg),
      ),
      title:
          Text(tx.category?.name ?? '', style: const TextStyle(fontSize: 14)),
      subtitle: (place == null && tx.note == null)
          ? null
          : Row(
              children: [
                if (place != null)
                  Flexible(
                    child: Text(place,
                        style: TextStyle(fontSize: 12, color: muted),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ),
                if (place != null && tx.note != null)
                  Text(' · ', style: TextStyle(fontSize: 12, color: muted)),
                if (tx.note != null)
                  Expanded(
                    child: Text(tx.note!,
                        style: const TextStyle(fontSize: 12),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ),
              ],
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isTransfer)
            Text(formatCurrency(tx.amount),
                style: TextStyle(
                    color: fg, fontSize: 14, fontWeight: FontWeight.w600))
          else
            AmountText(amount: tx.amount, isExpense: isExpense),
          if (tx.isLinked)
            IconButton(
              icon: const Icon(Icons.link, size: 20),
              tooltip: 'Giao dịch liên kết',
              onPressed: () => showLinkedTxInfo(context, tx),
            )
          else
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'edit') {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => AddTransactionScreen(transaction: tx)),
                  );
                } else if (v == 'delete') {
                  final ok = await showConfirmDialog(context,
                      title: 'Xóa giao dịch',
                      content: 'Bạn chắc chắn muốn xóa giao dịch này?');
                  if (ok) await onDelete();
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: Text('Sửa')),
                const PopupMenuItem(
                    value: 'delete',
                    child: Text('Xóa', style: TextStyle(color: Colors.red))),
              ],
            ),
        ],
      ),
    );
  }
}
