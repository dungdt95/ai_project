import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/time_format.dart';
import '../../data/journal_providers.dart';
import '../../data/plan_providers.dart';
import '../../models/journal_entry.dart';
import '../shared_states.dart';
import 'journal_widgets.dart';

/// Tên hiển thị khi món của lần nấu đã bị xoá khỏi thư viện.
const String missingRecipeLabel = 'Món không còn trong thư viện';

/// Nhật ký bếp: các lần nấu, mới nhất trước; lọc theo món.
class JournalScreen extends ConsumerStatefulWidget {
  const JournalScreen({super.key});

  @override
  ConsumerState<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends ConsumerState<JournalScreen> {
  String? _recipeId;

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(journalListProvider);
    final library = ref.watch(libraryByIdProvider).value ?? const {};
    String titleOf(String id) => library[id]?.title ?? missingRecipeLabel;
    return Scaffold(
      appBar: AppBar(title: const Text('Nhật ký bếp')),
      body: list.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          message: 'Không tải được nhật ký bếp.',
          onRetry: () => ref.invalidate(journalListProvider),
        ),
        data: (all) {
          if (all.isEmpty) {
            return const EmptyView(
              message:
                  'Chưa có lần nấu nào.\nNấu xong một món và bấm "Hoàn thành" '
                  'để lưu lại ở đây.',
              icon: Icons.menu_book_outlined,
            );
          }
          final ids = <String>{for (final e in all) e.recipeId};
          final selected = ids.contains(_recipeId) ? _recipeId : null;
          final shown = [
            for (final e in all)
              if (selected == null || e.recipeId == selected) e,
          ];
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: DropdownButtonFormField<String?>(
                  initialValue: selected,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Lọc theo món',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Tất cả món'),
                    ),
                    for (final id in ids)
                      DropdownMenuItem(
                        value: id,
                        child: Text(
                          titleOf(id),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _recipeId = v),
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  itemCount: shown.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) => _JournalTile(
                    entry: shown[i],
                    title: titleOf(shown[i].recipeId),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _JournalTile extends StatelessWidget {
  const _JournalTile({required this.entry, required this.title});

  final JournalEntry entry;
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final note = entry.note.trim();
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push('/journal/${entry.id}'),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: JournalPhoto(path: entry.photoPath, size: 72),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(
                      formatDateTimeVi(
                        DateTime.fromMillisecondsSinceEpoch(entry.cookedAtMs),
                      ),
                      style: theme.textTheme.bodySmall,
                    ),
                    if (entry.rating != null) StarRating(value: entry.rating),
                    if (note.isNotEmpty)
                      Text(
                        note,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
