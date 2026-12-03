import 'package:flutter/material.dart';

import '../../models/journal_entry.dart';
import 'journal_editor.dart';

/// Sheet tuỳ chọn "Ghi nhật ký" sau khi bấm Hoàn thành; đóng/Bỏ qua đều không mất
/// lần nấu (bản ghi đã được tạo trước đó). [entry] là lần nấu vừa ghi.
Future<void> showJournalSheet(
  BuildContext context, {
  required JournalEntry entry,
  required String recipeTitle,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.9,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Ghi nhật ký bếp',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              Text(recipeTitle, style: Theme.of(ctx).textTheme.bodyMedium),
              const SizedBox(height: 12),
              JournalEditor(
                entry: entry,
                recipeTitle: recipeTitle,
                onSkip: () => Navigator.of(ctx).pop(),
                onSaved: (_) => Navigator.of(ctx).pop(),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
