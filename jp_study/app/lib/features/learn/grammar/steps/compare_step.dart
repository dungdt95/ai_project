import 'package:flutter/material.dart';

import '../../../../data/grammar/compare_table.dart';
import '../grammar_tabs.dart';

/// Bước 3 "So sánh": `compare_notes` dạng bảng nếu chuỗi có dạng bảng đơn giản (các ô cách nhau bằng `|`),
/// không thì khung chữ như tab "Ví dụ & So sánh" của M8.
class CompareStep extends StatelessWidget {
  const CompareStep({super.key, required this.notes});

  final String notes;

  @override
  Widget build(BuildContext context) {
    final table = parseCompareTable(notes);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Phân biệt mẫu dễ nhầm', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (table == null) GrammarCompareBox(notes: notes) else _CompareTable(rows: table),
      ],
    );
  }
}

class _CompareTable extends StatelessWidget {
  const _CompareTable({required this.rows});

  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final width = rows.first.length;
    return Table(
      key: const ValueKey('grammar_compare_table'),
      border: TableBorder.all(color: scheme.outlineVariant),
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        for (var r = 0; r < rows.length; r++)
          TableRow(
            decoration: BoxDecoration(color: r == 0 ? scheme.tertiaryContainer : null),
            children: [
              for (var c = 0; c < width; c++)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    rows[r][c],
                    style: TextStyle(
                      fontWeight: r == 0 || c == 0 ? FontWeight.bold : FontWeight.normal,
                      color: r == 0 ? scheme.onTertiaryContainer : null,
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
