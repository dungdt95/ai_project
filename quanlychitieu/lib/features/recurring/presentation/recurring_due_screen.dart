import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/providers/finance_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/icon_map.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../data/models/recurring_transaction.dart';

/// Danh sách các kỳ định kỳ thủ công đã đến hạn; mỗi kỳ chọn Tạo hoặc Bỏ qua.
class RecurringDueScreen extends ConsumerStatefulWidget {
  const RecurringDueScreen({super.key});

  @override
  ConsumerState<RecurringDueScreen> createState() => _RecurringDueScreenState();
}

class _RecurringDueScreenState extends ConsumerState<RecurringDueScreen> {
  /// Chặn bấm liên tiếp khi thao tác trước chưa xong.
  bool _busy = false;

  Future<void> _act(DueOccurrence o, {required bool create}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final done = create ? await recurringService.confirm(o) : await recurringService.skip(o);
      if (!mounted) return;
      if (!done) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Kỳ này đã được xử lý trước đó')));
      }
      bumpDataVersion(ref);
    } catch (e) {
      debugPrint('Xử lý kỳ định kỳ lỗi: ${e.runtimeType}');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Không thực hiện được. Vui lòng thử lại.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncData = ref.watch(pendingRecurringProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Định kỳ đến hạn')),
      body: asyncData.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) {
          debugPrint('Tải định kỳ đến hạn lỗi: ${e.runtimeType}');
          return const Center(child: Text('Không tải được danh sách'));
        },
        data: (items) {
          if (items.isEmpty) {
            return const EmptyState(
                message: 'Không còn khoản định kỳ nào đến hạn', icon: Icons.event_available);
          }
          // Chỉ kỳ đầu của mỗi mẫu xử lý được (đúng thứ tự); các kỳ sau mở dần.
          final firstOfTemplate = <int>{};
          return ListView.builder(
            itemCount: items.length,
            itemBuilder: (_, i) {
              final o = items[i];
              final t = o.template;
              final actionable = firstOfTemplate.add(t.id!);
              final color = t.type == 'income' ? AppColors.income : AppColors.expense;
              return Card(
                margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(iconFromString(t.categoryIcon),
                              color: colorFromHex(t.categoryColor)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${t.categoryName ?? 'Danh mục'} · ${formatDateFromString(o.dueDate)}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          Text(
                            '${t.type == 'income' ? '+' : '-'}${formatCompact(t.amount)}',
                            style: TextStyle(fontWeight: FontWeight.bold, color: color),
                          ),
                        ],
                      ),
                      if (t.note != null) ...[
                        const SizedBox(height: 4),
                        Text(t.note!, maxLines: 2, overflow: TextOverflow.ellipsis),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed:
                                actionable && !_busy ? () => _act(o, create: false) : null,
                            child: const Text('Bỏ qua'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed:
                                actionable && !_busy ? () => _act(o, create: true) : null,
                            child: const Text('Tạo giao dịch'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
