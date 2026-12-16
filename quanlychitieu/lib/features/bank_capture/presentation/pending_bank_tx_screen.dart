import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/providers/finance_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/icon_map.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../data/models/category.dart';
import '../../../data/models/pending_bank_transaction.dart';
import '../../../data/models/wallet.dart';
import '../../../data/repositories/category_repository.dart';
import '../../../data/repositories/pending_bank_tx_repository.dart';

final _catRepo = CategoryRepository();
final _pendingRepo = PendingBankTxRepository();

final _expenseCategoriesProvider = FutureProvider<List<Category>>((ref) {
  ref.watch(dataVersionProvider);
  return _catRepo.getAll(type: 'expense');
});

/// Màn hình duyệt các giao dịch chi tiêu được gợi ý từ thông báo ngân hàng.
class PendingBankTxScreen extends ConsumerStatefulWidget {
  const PendingBankTxScreen({super.key});

  @override
  ConsumerState<PendingBankTxScreen> createState() =>
      _PendingBankTxScreenState();
}

class _PendingBankTxScreenState extends ConsumerState<PendingBankTxScreen> {
  final Set<int> _busyIds = <int>{};
  bool _dismissingAll = false;

  Future<void> _dismissAll() async {
    if (_dismissingAll) return;
    final ok = await showConfirmDialog(
      context,
      title: 'Bỏ qua tất cả',
      content:
          'Toàn bộ giao dịch ngân hàng đang chờ duyệt sẽ bị bỏ qua. Bạn có chắc chắn?',
      confirmText: 'Bỏ qua tất cả',
      confirmColor: Theme.of(context).colorScheme.error,
    );
    if (!ok || !mounted) return;

    setState(() => _dismissingAll = true);
    try {
      await _pendingRepo.dismissAllPending();
      if (!mounted) return;
      bumpDataVersion(ref);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã bỏ qua tất cả giao dịch chờ duyệt')),
      );
    } catch (e) {
      debugPrint('Bỏ qua tất cả giao dịch ngân hàng lỗi: ${e.runtimeType}');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không thực hiện được. Vui lòng thử lại.')),
        );
      }
    } finally {
      if (mounted) setState(() => _dismissingAll = false);
    }
  }

  Future<void> _approveItem({
    required PendingBankTransaction tx,
    required int categoryId,
    required int walletId,
    required String? note,
  }) async {
    final id = tx.id;
    if (id == null || _busyIds.contains(id) || _dismissingAll) return;

    setState(() => _busyIds.add(id));
    try {
      final createdId = await _pendingRepo.approve(
        pendingId: id,
        amount: tx.amount,
        categoryId: categoryId,
        walletId: walletId,
        date: tx.txDate,
        note: note,
      );
      if (!mounted) return;
      bumpDataVersion(ref);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            createdId != null
                ? 'Đã thêm chi tiêu ${formatCurrency(tx.amount)}'
                : 'Giao dịch này đã được xử lý trước đó',
          ),
        ),
      );
    } on PendingBankTxException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (e) {
      debugPrint('Duyệt giao dịch ngân hàng lỗi: ${e.runtimeType}');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không thêm được giao dịch. Vui lòng thử lại.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(id));
    }
  }

  Future<void> _dismissItem(PendingBankTransaction tx) async {
    final id = tx.id;
    if (id == null || _busyIds.contains(id) || _dismissingAll) return;

    setState(() => _busyIds.add(id));
    try {
      final done = await _pendingRepo.dismiss(id);
      if (!mounted) return;
      bumpDataVersion(ref);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            done
                ? 'Đã bỏ qua giao dịch'
                : 'Giao dịch này đã được xử lý trước đó',
          ),
        ),
      );
    } catch (e) {
      debugPrint('Bỏ qua giao dịch ngân hàng lỗi: ${e.runtimeType}');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không thực hiện được. Vui lòng thử lại.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final pendingAsync = ref.watch(pendingBankTxProvider);
    final categoriesAsync = ref.watch(_expenseCategoriesProvider);
    final walletsAsync = ref.watch(walletsProvider);

    final hasPending = pendingAsync.valueOrNull?.isNotEmpty == true;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Giao dịch ngân hàng chờ duyệt'),
        actions: [
          if (hasPending)
            TextButton(
              onPressed: _dismissingAll ? null : _dismissAll,
              child: const Text('Bỏ qua tất cả'),
            ),
          IconButton(
            tooltip: 'Cài đặt đọc thông báo',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () =>
                Navigator.pushNamed(context, '/bank-capture-settings'),
          ),
        ],
      ),
      body: pendingAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) {
          debugPrint('Tải giao dịch chờ duyệt lỗi: ${e.runtimeType}');
          return _ErrorRetry(onRetry: () => bumpDataVersion(ref));
        },
        data: (items) {
          if (items.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const EmptyState(
                      icon: Icons.notifications_none_outlined,
                      message: 'Không có giao dịch ngân hàng nào đang chờ duyệt',
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () =>
                          Navigator.pushNamed(context, '/bank-capture-settings'),
                      icon: const Icon(Icons.settings_outlined),
                      label: const Text('Cài đặt đọc thông báo'),
                    ),
                  ],
                ),
              ),
            );
          }

          return categoriesAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) {
              debugPrint('Tải danh mục chi tiêu lỗi: ${e.runtimeType}');
              return _ErrorRetry(onRetry: () => bumpDataVersion(ref));
            },
            data: (categories) => walletsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) {
                debugPrint('Tải danh sách ví lỗi: ${e.runtimeType}');
                return _ErrorRetry(onRetry: () => bumpDataVersion(ref));
              },
              data: (allWallets) {
                final activeWallets = allWallets
                    .where((w) => !w.isArchived && w.id != null)
                    .toList();
                final validCategories =
                    categories.where((c) => c.id != null).toList();

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                  itemCount: items.length,
                  itemBuilder: (_, index) {
                    final tx = items[index];
                    final isBusy =
                        _dismissingAll || (tx.id != null && _busyIds.contains(tx.id));
                    return _PendingTxCard(
                      key: ValueKey('pending_bank_${tx.id ?? index}'),
                      tx: tx,
                      categories: validCategories,
                      wallets: activeWallets,
                      busy: isBusy,
                      onApprove: (catId, walletId, note) => _approveItem(
                        tx: tx,
                        categoryId: catId,
                        walletId: walletId,
                        note: note,
                      ),
                      onDismiss: () => _dismissItem(tx),
                    );
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _ErrorRetry extends StatelessWidget {
  final VoidCallback onRetry;
  const _ErrorRetry({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Không tải được danh sách giao dịch.'),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Thử lại'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PendingTxCard extends StatefulWidget {
  final PendingBankTransaction tx;
  final List<Category> categories;
  final List<Wallet> wallets;
  final bool busy;
  final void Function(int categoryId, int walletId, String? note) onApprove;
  final VoidCallback onDismiss;

  const _PendingTxCard({
    super.key,
    required this.tx,
    required this.categories,
    required this.wallets,
    required this.busy,
    required this.onApprove,
    required this.onDismiss,
  });

  @override
  State<_PendingTxCard> createState() => _PendingTxCardState();
}

class _PendingTxCardState extends State<_PendingTxCard> {
  late final TextEditingController _noteCtrl;
  int? _categoryId;
  int? _walletId;

  @override
  void initState() {
    super.initState();
    _noteCtrl = TextEditingController(text: widget.tx.suggestedNote ?? '');
    _syncSelections();
  }

  @override
  void didUpdateWidget(covariant _PendingTxCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncSelections();
  }

  void _syncSelections() {
    final cats = widget.categories;
    if (cats.isEmpty) {
      _categoryId = null;
    } else if (_categoryId == null || !cats.any((c) => c.id == _categoryId)) {
      final suggested = widget.tx.suggestedCategoryId;
      _categoryId = (suggested != null && cats.any((c) => c.id == suggested))
          ? suggested
          : cats.first.id;
    }

    final wals = widget.wallets;
    if (wals.isEmpty) {
      _walletId = null;
    } else if (_walletId == null || !wals.any((w) => w.id == _walletId)) {
      final suggested = widget.tx.suggestedWalletId;
      _walletId = (suggested != null && wals.any((w) => w.id == suggested))
          ? suggested
          : wals.first.id;
    }
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tx = widget.tx;
    final canApprove =
        !widget.busy && _categoryId != null && _walletId != null;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          tx.bankName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                      Text(
                        formatDateFromString(tx.txDate),
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      '-${formatCurrency(tx.amount)}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.expense,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (widget.categories.isEmpty)
              Text(
                'Chưa có danh mục chi tiêu. Hãy tạo danh mục trước.',
                style: TextStyle(fontSize: 13, color: scheme.error),
              )
            else
              DropdownButtonFormField<int>(
                key: ValueKey(
                    'cat_${tx.id}_${_categoryId}_${widget.categories.length}'),
                initialValue: _categoryId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Danh mục chi tiêu',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final c in widget.categories)
                    DropdownMenuItem<int>(
                      value: c.id,
                      child: Row(
                        children: [
                          Icon(
                            iconFromString(c.icon),
                            size: 18,
                            color: colorFromHex(c.color),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              c.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                onChanged: widget.busy
                    ? null
                    : (v) => setState(() => _categoryId = v),
              ),
            const SizedBox(height: 10),
            if (widget.wallets.isEmpty)
              Text(
                'Chưa có ví hoạt động. Hãy tạo ví trước.',
                style: TextStyle(fontSize: 13, color: scheme.error),
              )
            else
              DropdownButtonFormField<int>(
                key: ValueKey(
                    'wal_${tx.id}_${_walletId}_${widget.wallets.length}'),
                initialValue: _walletId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Ví thanh toán',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final w in widget.wallets)
                    DropdownMenuItem<int>(
                      value: w.id,
                      child: Row(
                        children: [
                          Icon(WalletTypes.icon(w.type), size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              w.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                onChanged: widget.busy
                    ? null
                    : (v) => setState(() => _walletId = v),
              ),
            const SizedBox(height: 10),
            TextField(
              controller: _noteCtrl,
              enabled: !widget.busy,
              maxLength: 120,
              decoration: const InputDecoration(
                labelText: 'Ghi chú',
                isDense: true,
                counterText: '',
                border: OutlineInputBorder(),
              ),
            ),
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 8),
                dense: true,
                title: Text(
                  'Xem thông báo gốc',
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (tx.rawTitle != null && tx.rawTitle!.isNotEmpty) ...[
                          Text(
                            tx.rawTitle!,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                        ],
                        Text(
                          tx.rawBody,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: widget.busy ? null : widget.onDismiss,
                    child: const Text('Bỏ qua'),
                  ),
                  FilledButton(
                    onPressed: canApprove
                        ? () {
                            final note = _noteCtrl.text.trim();
                            widget.onApprove(
                              _categoryId!,
                              _walletId!,
                              note.isEmpty ? null : note,
                            );
                          }
                        : null,
                    child: widget.busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Đồng ý thêm'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
