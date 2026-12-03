import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/time_format.dart';
import '../../data/journal_providers.dart';
import '../../data/plan_providers.dart';
import '../../models/journal_entry.dart';
import '../shared_states.dart';
import 'journal_editor.dart';
import 'journal_screen.dart' show missingRecipeLabel;
import 'journal_widgets.dart';

/// Chi tiết một lần nấu: ảnh, sao, ghi chú, nhận xét AI; sửa / xoá.
class JournalDetailScreen extends ConsumerStatefulWidget {
  const JournalDetailScreen({super.key, required this.entryId});

  final int entryId;

  @override
  ConsumerState<JournalDetailScreen> createState() =>
      _JournalDetailScreenState();
}

class _JournalDetailScreenState extends ConsumerState<JournalDetailScreen> {
  bool _editing = false;

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá lần nấu này?'),
        content: const Text(
          'Ảnh, sao và ghi chú của lần nấu này sẽ bị xoá và không khôi phục được.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Giữ lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    try {
      await ref.read(journalServiceProvider).delete(widget.entryId);
    } on Object {
      messenger.showSnackBar(
        const SnackBar(content: Text('Không xoá được. Hãy thử lại.')),
      );
      return;
    }
    ref.read(journalRevisionProvider.notifier).bump();
    if (router.canPop()) router.pop();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(journalEntryProvider(widget.entryId));
    final library = ref.watch(libraryByIdProvider).value ?? const {};
    return async.when(
      loading: () => Scaffold(appBar: AppBar(), body: const LoadingView()),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorView(
          message: 'Không đọc được nhật ký này.',
          onRetry: () => ref.invalidate(journalEntryProvider(widget.entryId)),
        ),
      ),
      data: (entry) {
        if (entry == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyView(
              message: 'Không tìm thấy lần nấu này.',
              icon: Icons.menu_book_outlined,
            ),
          );
        }
        final recipe = library[entry.recipeId];
        final title = recipe?.title ?? missingRecipeLabel;
        return Scaffold(
          appBar: AppBar(
            title: Text(_editing ? 'Sửa nhật ký' : 'Nhật ký bếp'),
            actions: [
              if (!_editing)
                IconButton(
                  tooltip: 'Sửa',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => setState(() => _editing = true),
                ),
              IconButton(
                tooltip: 'Xoá',
                icon: const Icon(Icons.delete_outline),
                onPressed: _delete,
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_editing)
                JournalEditor(
                  entry: entry,
                  recipeTitle: title,
                  onSaved: (_) => setState(() => _editing = false),
                )
              else
                _View(
                  entry: entry,
                  title: title,
                  onOpenRecipe: recipe == null
                      ? null
                      : () => context.push('/recipes/${recipe.id}'),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _View extends StatelessWidget {
  const _View({required this.entry, required this.title, this.onOpenRecipe});

  final JournalEntry entry;
  final String title;
  final VoidCallback? onOpenRecipe;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final note = entry.note.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (entry.photoPath != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                height: 260,
                child: JournalPhoto(path: entry.photoPath),
              ),
            ),
          ),
        Text(title, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text(
          '${formatDateTimeVi(DateTime.fromMillisecondsSinceEpoch(entry.cookedAtMs))}'
          ' · ${entry.servings} người',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 8),
        if (entry.rating != null)
          Align(
            alignment: Alignment.centerLeft,
            child: StarRating(value: entry.rating, size: 28),
          ),
        if (note.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Ghi chú', style: theme.textTheme.titleMedium),
          Text(note, style: theme.textTheme.bodyLarge),
        ],
        if (entry.aiFeedback != null) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.auto_awesome, size: 18),
                      const SizedBox(width: 6),
                      Text('AI nhận xét', style: theme.textTheme.titleMedium),
                    ],
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    entry.aiFeedback!,
                    style: theme.textTheme.bodyLarge,
                  ),
                ],
              ),
            ),
          ),
        ],
        if (!entry.hasDetails)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              'Lần nấu này chưa có ảnh, sao hay ghi chú. Bấm biểu tượng bút để thêm.',
              style: theme.textTheme.bodyLarge,
            ),
          ),
        if (onOpenRecipe != null)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: OutlinedButton.icon(
              onPressed: onOpenRecipe,
              icon: const Icon(Icons.menu_book),
              label: const Text('Xem công thức'),
            ),
          ),
      ],
    );
  }
}
