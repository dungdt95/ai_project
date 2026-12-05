import 'package:flutter/material.dart';

import '../../core/utils/money_format.dart';
import '../../models/item.dart';

/// Kết quả hộp thoại sửa hồ sơ.
class ItemEdit {
  const ItemEdit({
    required this.title,
    required this.notes,
    this.price,
    this.currency,
  });

  final String title;
  final String notes;

  /// Giá mua (chỉ quần áo); null = không có.
  final int? price;
  final String? currency;
}

/// Hộp thoại sửa tên / ghi chú và (quần áo) giá mua, mặc định VND.
Future<ItemEdit?> showItemEditDialog(
  BuildContext context, {
  required Item item,
  required bool showPrice,
}) {
  return showDialog<ItemEdit>(
    context: context,
    builder: (_) => _ItemEditDialog(item: item, showPrice: showPrice),
  );
}

class _ItemEditDialog extends StatefulWidget {
  const _ItemEditDialog({required this.item, required this.showPrice});

  final Item item;
  final bool showPrice;

  @override
  State<_ItemEditDialog> createState() => _ItemEditDialogState();
}

class _ItemEditDialogState extends State<_ItemEditDialog> {
  late final TextEditingController _title = TextEditingController(
    text: widget.item.title,
  );
  late final TextEditingController _notes = TextEditingController(
    text: widget.item.notes,
  );
  late final TextEditingController _price = TextEditingController(
    text: widget.item.purchasePrice?.toString() ?? '',
  );
  late String _currency = normalizeCurrency(widget.item.purchaseCurrency);
  String? _priceError;

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    _price.dispose();
    super.dispose();
  }

  void _save() {
    int? price;
    if (widget.showPrice && _price.text.trim().isNotEmpty) {
      final n = parseLooseNumber(_price.text);
      if (n == null) {
        setState(() => _priceError = 'Hãy nhập số lớn hơn 0, ví dụ 150000.');
        return;
      }
      price = n.round();
    }
    Navigator.pop(
      context,
      ItemEdit(
        title: _title.text,
        notes: _notes.text.trim(),
        price: price,
        currency: price == null ? null : _currency,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Sửa thông tin'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('edit_title'),
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Tên hồ sơ'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('edit_notes'),
              controller: _notes,
              minLines: 2,
              maxLines: 5,
              decoration: const InputDecoration(labelText: 'Ghi chú'),
            ),
            if (widget.showPrice) ...[
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('edit_price'),
                      controller: _price,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Giá mua',
                        errorText: _priceError,
                      ),
                      onChanged: (_) {
                        if (_priceError != null) {
                          setState(() => _priceError = null);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  DropdownButton<String>(
                    key: const Key('edit_currency'),
                    value: _currency,
                    items: [
                      for (final c in supportedCurrencies)
                        DropdownMenuItem(value: c, child: Text(c)),
                    ],
                    onChanged: (v) =>
                        setState(() => _currency = v ?? _currency),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Huỷ'),
        ),
        FilledButton(onPressed: _save, child: const Text('Lưu')),
      ],
    );
  }
}
