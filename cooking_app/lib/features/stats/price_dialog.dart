import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/stats_settings.dart';

/// Hộp thoại chỉnh giá ăn ngoài / chi phí tự nấu mỗi suất (0 – 1.000.000 đ).
/// Trả về cài đặt mới, hoặc null nếu huỷ.
Future<StatsSettings?> showPriceDialog(
  BuildContext context,
  StatsSettings current,
) {
  return showDialog<StatsSettings>(
    context: context,
    builder: (ctx) => _PriceDialog(current: current),
  );
}

class _PriceDialog extends StatefulWidget {
  const _PriceDialog({required this.current});

  final StatsSettings current;

  @override
  State<_PriceDialog> createState() => _PriceDialogState();
}

class _PriceDialogState extends State<_PriceDialog> {
  late final TextEditingController _outside = TextEditingController(
    text: '${widget.current.outsideMealPrice}',
  );
  late final TextEditingController _home = TextEditingController(
    text: '${widget.current.homeMealPrice}',
  );
  String? _error;

  @override
  void dispose() {
    _outside.dispose();
    _home.dispose();
    super.dispose();
  }

  int? _parse(String text) {
    final v = int.tryParse(text.trim());
    if (v == null || v < StatsSettings.minPrice || v > StatsSettings.maxPrice) {
      return null;
    }
    return v;
  }

  void _save() {
    final outside = _parse(_outside.text);
    final home = _parse(_home.text);
    if (outside == null || home == null) {
      setState(() => _error = 'Nhập số từ 0 đến 1.000.000 đồng.');
      return;
    }
    Navigator.of(context)
        .pop(StatsSettings(outsideMealPrice: outside, homeMealPrice: home));
  }

  @override
  Widget build(BuildContext context) {
    Widget field(TextEditingController c, String label) => TextField(
      controller: c,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(
        labelText: label,
        suffixText: '₫',
        border: const OutlineInputBorder(),
      ),
    );
    return AlertDialog(
      title: const Text('Giá ước tính mỗi suất'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            field(_outside, 'Giá một suất ăn ngoài'),
            const SizedBox(height: 12),
            field(_home, 'Chi phí tự nấu một suất'),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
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
}
