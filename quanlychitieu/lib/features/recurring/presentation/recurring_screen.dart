import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/providers/finance_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/icon_map.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../data/models/recurring_transaction.dart';
import '../../../data/repositories/recurring_repository.dart';
import 'recurring_form_screen.dart';

final _recurringRepo = RecurringRepository();

const _weekdayNames = ['Thứ 2', 'Thứ 3', 'Thứ 4', 'Thứ 5', 'Thứ 6', 'Thứ 7', 'Chủ nhật'];

String weekdayLabel(int day) => _weekdayNames[(day - 1).clamp(0, 6)];

String scheduleLabel(RecurringTransaction r) =>
    r.isWeekly ? 'Hằng tuần, ${weekdayLabel(r.dayOfPeriod)}' : 'Hằng tháng, ngày ${r.dayOfPeriod}';

class RecurringScreen extends ConsumerWidget {
  const RecurringScreen({super.key});

  void _open(BuildContext context, [RecurringTransaction? r]) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => RecurringFormScreen(recurring: r)),
      );

  Future<void> _toggle(BuildContext context, WidgetRef ref, RecurringTransaction r, bool v) async {
    try {
      await _recurringRepo.setActive(r.id!, v);
    } catch (e) {
      debugPrint('Đổi trạng thái định kỳ lỗi: ${e.runtimeType}');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Không thực hiện được. Vui lòng thử lại.')));
      }
      return;
    }
    if (context.mounted) bumpDataVersion(ref);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, RecurringTransaction r) async {
    final ok = await showConfirmDialog(context,
        title: 'Xóa giao dịch định kỳ',
        content: 'Xóa mẫu định kỳ này? Các giao dịch đã tạo vẫn được giữ lại.');
    if (!ok) return;
    try {
      await _recurringRepo.delete(r.id!);
    } catch (e) {
      debugPrint('Xóa định kỳ lỗi: ${e.runtimeType}');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Không xóa được. Vui lòng thử lại.')));
      }
      return;
    }
    if (context.mounted) bumpDataVersion(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncData = ref.watch(recurringListProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Giao dịch định kỳ')),
      body: asyncData.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) {
          debugPrint('Tải định kỳ lỗi: ${e.runtimeType}');
          return const Center(child: Text('Không tải được danh sách'));
        },
        data: (items) {
          if (items.isEmpty) {
            return const EmptyState(
              message: 'Chưa có giao dịch định kỳ.\nBấm + để thêm lương, tiền nhà, hóa đơn...',
              icon: Icons.event_repeat,
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 88),
            itemCount: items.length,
            itemBuilder: (_, i) {
              final r = items[i];
              final isIncome = r.type == 'income';
              final color = isIncome ? AppColors.income : AppColors.expense;
              return Opacity(
                opacity: r.isActive ? 1 : 0.55,
                child: ListTile(
                  onTap: () => _open(context, r),
                  leading: CircleAvatar(
                    backgroundColor: colorFromHex(r.categoryColor).withValues(alpha: 0.15),
                    child: Icon(iconFromString(r.categoryIcon),
                        color: colorFromHex(r.categoryColor), size: 20),
                  ),
                  title: Text(r.categoryName ?? 'Danh mục',
                      overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    '${scheduleLabel(r)}\n'
                    '${r.isActive ? 'Kỳ tới: ${formatDateFromString(r.nextDate)}' : 'Đang tạm dừng'}'
                    '${r.autoCreate ? ' · Tự động' : ''}',
                  ),
                  isThreeLine: true,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${isIncome ? '+' : '-'}${formatCompact(r.amount)}',
                          style: TextStyle(fontWeight: FontWeight.bold, color: color)),
                      PopupMenuButton<String>(
                        onSelected: (v) {
                          if (v == 'toggle') _toggle(context, ref, r, !r.isActive);
                          if (v == 'delete') _delete(context, ref, r);
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(
                              value: 'toggle', child: Text(r.isActive ? 'Tạm dừng' : 'Bật lại')),
                          const PopupMenuItem(value: 'delete', child: Text('Xóa')),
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
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab_recurring',
        onPressed: () => _open(context),
        child: const Icon(Icons.add),
      ),
    );
  }
}
