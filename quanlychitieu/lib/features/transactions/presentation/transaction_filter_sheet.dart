import 'package:flutter/material.dart';
import '../../../core/utils/formatters.dart';

import '../../../data/models/category.dart';
import '../../../data/models/transaction_filter.dart';
import '../../../data/models/wallet.dart';

/// Hiện BottomSheet lọc theo danh mục / ví / khoảng tiền.
/// Trả về bộ lọc mới (chỉ 4 trường này có ý nghĩa), hoặc null nếu đóng sheet.
Future<TransactionFilter?> showTransactionFilterSheet(
  BuildContext context, {
  required TransactionFilter current,
  required List<Category> categories,
  required List<Wallet> wallets,
}) {
  return showModalBottomSheet<TransactionFilter>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _FilterSheet(current: current, categories: categories, wallets: wallets),
  );
}

class _FilterSheet extends StatefulWidget {
  final TransactionFilter current;
  final List<Category> categories;
  final List<Wallet> wallets;
  const _FilterSheet({required this.current, required this.categories, required this.wallets});

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late int? _categoryId = widget.current.categoryId;
  late int? _walletId = widget.current.walletId;
  late final _minCtrl = TextEditingController(text: _initial(widget.current.minAmount));
  late final _maxCtrl = TextEditingController(text: _initial(widget.current.maxAmount));

  static String _initial(double? v) =>
      v == null ? '' : ThousandsSeparatorFormatter.addDots(v.round().toString());

  @override
  void dispose() {
    _minCtrl.dispose();
    _maxCtrl.dispose();
    super.dispose();
  }

  void _apply() {
    final min = parseAmount(_minCtrl.text);
    final max = parseAmount(_maxCtrl.text);
    Navigator.pop(
      context,
      TransactionFilter(
        categoryId: _categoryId,
        walletId: _walletId,
        minAmount: min > 0 ? min : null,
        maxAmount: max > 0 ? max : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final min = parseAmount(_minCtrl.text);
    final max = parseAmount(_maxCtrl.text);
    final rangeInvalid = min > 0 && max > 0 && min > max;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Bộ lọc', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            DropdownButtonFormField<int?>(
              initialValue: widget.categories.any((c) => c.id == _categoryId) ? _categoryId : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Danh mục', border: OutlineInputBorder()),
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('Tất cả danh mục')),
                ...widget.categories.map((c) => DropdownMenuItem<int?>(
                      value: c.id,
                      child: Text('${c.name} (${c.type == 'income' ? 'Thu' : 'Chi'})',
                          overflow: TextOverflow.ellipsis),
                    )),
              ],
              onChanged: (v) => setState(() => _categoryId = v),
            ),
            const SizedBox(height: 16),
            const Text('Ví', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final w in widget.wallets)
                  ChoiceChip(
                    label: Text(w.name),
                    selected: _walletId == w.id,
                    onSelected: (sel) => setState(() => _walletId = sel ? w.id : null),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: _amountField(_minCtrl, 'Từ số tiền')),
                const SizedBox(width: 12),
                Expanded(child: _amountField(_maxCtrl, 'Đến số tiền')),
              ],
            ),
            if (rangeInvalid)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Số tiền "Từ" phải nhỏ hơn "Đến"',
                    style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12)),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context, const TransactionFilter()),
                  child: const Text('Xóa lọc'),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: rangeInvalid ? null : _apply,
                  child: const Text('Áp dụng'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _amountField(TextEditingController ctrl, String label) => TextField(
        controller: ctrl,
        keyboardType: TextInputType.number,
        inputFormatters: [ThousandsSeparatorFormatter()],
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: label,
          suffixText: 'đ',
          border: const OutlineInputBorder(),
        ),
      );
}
