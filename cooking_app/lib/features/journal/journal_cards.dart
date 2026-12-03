import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/time_format.dart';
import '../../data/journal_providers.dart';
import 'journal_widgets.dart';

/// Khối "Lần nấu gần nhất" ở Chi tiết món (ngày, sao, ghi chú); ẩn nếu chưa nấu.
class LastCookedCard extends ConsumerWidget {
  const LastCookedCard({super.key, required this.recipeId});

  final String recipeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entry = ref.watch(lastCookedProvider(recipeId)).value;
    if (entry == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final note = entry.note.trim();
    return Card(
      margin: const EdgeInsets.only(top: 16),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push('/journal/${entry.id}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (entry.photoPath != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: JournalPhoto(path: entry.photoPath, size: 64),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Lần nấu gần nhất',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatDateTimeVi(
                        DateTime.fromMillisecondsSinceEpoch(entry.cookedAtMs),
                      ),
                      style: theme.textTheme.bodyMedium,
                    ),
                    if (entry.rating != null) StarRating(value: entry.rating),
                    if (note.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          note,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge,
                        ),
                      ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

/// Home: số lần tự nấu trong 7 ngày gần nhất (chuẩn bị cho streak Phase 3).
class CookedThisWeekCard extends ConsumerWidget {
  const CookedThisWeekCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(cookedLast7DaysProvider).value;
    if (count == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Card(
        child: ListTile(
          leading: const Icon(Icons.local_fire_department, size: 32),
          title: Text(
            count == 0
                ? 'Tuần này bạn chưa nấu lần nào'
                : 'Tuần này bạn đã tự nấu $count lần',
          ),
          subtitle: const Text('Xem Nhật ký bếp'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/journal'),
        ),
      ),
    );
  }
}
