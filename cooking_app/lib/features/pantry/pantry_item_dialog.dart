import 'package:flutter/material.dart';

import '../../core/utils/grocery_category.dart';
import '../../core/utils/pantry_logic.dart';
import '../../models/pantry_item.dart';

/// Hộp thoại sửa một món trong tủ lạnh; trả về món đã sửa hoặc null nếu huỷ.
Future<PantryItem?> showPantryItemDialog(
  BuildContext context,
  PantryItem item,
  DateTime now,
) => showDialog<PantryItem>(
  context: context,
  builder: (_) => _PantryItemDialog(item: item, now: now),
);

class _PantryItemDialog extends StatefulWidget {
  const _PantryItemDialog({required this.item, required this.now});

  final PantryItem item;
  final DateTime now;

  @override
  State<_PantryItemDialog> createState() => _PantryItemDialogState();
}

class _PantryItemDialogState extends State<_PantryItemDialog> {
  late final TextEditingController _name;
  late final TextEditingController _qty;
  late final TextEditingController _unit;
  late GroceryCategory _category;
  int? _expiresAtMs;
  String? _error;

  @override
  void initState() {
    super.initState();
    final i = widget.item;
    _name = TextEditingController(text: i.name);
    _qty = TextEditingController(text: _formatQty(i.quantity));
    _unit = TextEditingController(text: i.unit);
    _category = i.category;
    _expiresAtMs = i.expiresAtMs;
  }

  static String _formatQty(double? q) {
    if (q == null) return '';
    return q == q.roundToDouble() ? q.toInt().toString() : q.toString();
  }

  @override
  void dispose() {
    _name.dispose();
    _qty.dispose();
    _unit.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final base = _expiresAtMs == null
        ? widget.now
        : DateTime.fromMillisecondsSinceEpoch(_expiresAtMs!);
    final picked = await showDatePicker(
      context: context,
      initialDate: base,
      firstDate: DateTime(widget.now.year - 1),
      lastDate: DateTime(widget.now.year + 3),
    );
    if (picked != null) setState(() => _expiresAtMs = expiryMsFromDate(picked));
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Hãy nhập tên.');
      return;
    }
    final qtyText = _qty.text.trim().replaceAll(',', '.');
    double? qty;
    if (qtyText.isNotEmpty) {
      qty = double.tryParse(qtyText);
      if (qty == null || qty < 0) {
        setState(() => _error = 'Số lượng không hợp lệ.');
        return;
      }
    }
    Navigator.of(context).pop(
      widget.item.copyWith(
        name: name,
        quantity: qty,
        unit: _unit.text.trim(),
        category: _category,
        expiresAtMs: _expiresAtMs,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final exp = _expiresAtMs;
    return AlertDialog(
      title: const Text('Sửa đồ trong tủ lạnh'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Tên'),
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _qty,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Số lượng'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _unit,
                    decoration: const InputDecoration(labelText: 'Đơn vị'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButton<GroceryCategory>(
              value: _category,
              isExpanded: true,
              items: [
                for (final c in GroceryCategory.values)
                  DropdownMenuItem(value: c, child: Text(c.label)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _category = v);
              },
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    exp == null
                        ? 'Chưa đặt hạn dùng'
                        : 'Hạn: ${_dateText(exp)}',
                  ),
                ),
                TextButton(
                  onPressed: _pickDate,
                  child: const Text('Chọn ngày'),
                ),
                if (exp != null)
                  IconButton(
                    tooltip: 'Bỏ hạn dùng',
                    onPressed: () => setState(() => _expiresAtMs = null),
                    icon: const Icon(Icons.clear),
                  ),
              ],
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Huỷ'),
        ),
        FilledButton(onPressed: _save, child: const Text('Lưu')),
      ],
    );
  }

  static String _dateText(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.day}/${d.month}/${d.year}';
  }
}
