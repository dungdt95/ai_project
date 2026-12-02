import 'package:flutter/material.dart';
import '../../../services/export_service.dart';
import '../../../services/export_tables.dart';

enum _RangeChoice { thisMonth, thisYear, all, custom }

/// Hộp thoại chọn khoảng thời gian + định dạng, rồi xuất và chia sẻ. Dùng chung cho
/// Báo cáo và Cài đặt.
Future<void> startExportFlow(BuildContext context) async {
  final choice = await showDialog<(_RangeChoice, ExportFormat)>(
    context: context,
    builder: (_) => const _ExportDialog(),
  );
  if (choice == null || !context.mounted) return;

  final now = DateTime.now();
  ExportRange range;
  switch (choice.$1) {
    case _RangeChoice.thisMonth:
      range = ExportRange.thisMonth(now);
    case _RangeChoice.thisYear:
      range = ExportRange.thisYear(now);
    case _RangeChoice.all:
      range = const ExportRange.all();
    case _RangeChoice.custom:
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2000),
        lastDate: DateTime(now.year + 1, 12, 31),
        initialDateRange: DateTimeRange(start: DateTime(now.year, now.month, 1), end: now),
        helpText: 'Chọn khoảng thời gian',
        saveText: 'Xuất',
      );
      if (picked == null || !context.mounted) return;
      range = ExportRange.custom(picked.start, picked.end);
  }

  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(const SnackBar(content: Text('Đang tạo file...')));
  try {
    await ExportService().exportAndShare(range, choice.$2);
    messenger.hideCurrentSnackBar();
  } catch (e) {
    debugPrint('Xuất dữ liệu lỗi: ${e.runtimeType}');
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Không xuất được dữ liệu. Vui lòng thử lại.')));
  }
}

class _ExportDialog extends StatefulWidget {
  const _ExportDialog();

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  _RangeChoice _range = _RangeChoice.thisMonth;
  ExportFormat _format = ExportFormat.xlsx;

  static const _labels = {
    _RangeChoice.thisMonth: 'Tháng này',
    _RangeChoice.thisYear: 'Năm nay',
    _RangeChoice.all: 'Tất cả',
    _RangeChoice.custom: 'Tùy chọn...',
  };

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Xuất Excel'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Khoảng thời gian của giao dịch'),
            RadioGroup<_RangeChoice>(
              groupValue: _range,
              onChanged: (v) => setState(() => _range = v ?? _range),
              child: Column(
                children: [
                  for (final c in _RangeChoice.values)
                    RadioListTile<_RangeChoice>(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: c,
                      title: Text(_labels[c]!),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<ExportFormat>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: ExportFormat.xlsx, label: Text('Excel (.xlsx)')),
                ButtonSegment(value: ExportFormat.csv, label: Text('CSV')),
              ],
              selected: {_format},
              onSelectionChanged: (s) => setState(() => _format = s.first),
            ),
            const SizedBox(height: 8),
            Text(
              'Gồm: Giao dịch, Tổng hợp danh mục, Ví, Tiền gửi, Vay nợ. '
              'Ví, tiền gửi và vay nợ là số liệu hiện tại.',
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
        FilledButton(
          onPressed: () => Navigator.pop(context, (_range, _format)),
          child: const Text('Tiếp tục'),
        ),
      ],
    );
  }
}
