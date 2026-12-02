import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/providers/finance_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/icon_map.dart';
import '../../../core/widgets/budget_bar.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../data/models/budget.dart';
import '../../../data/models/category.dart';
import '../../../data/repositories/budget_repository.dart';
import '../../../data/repositories/category_repository.dart';

final _budgetRepo = BudgetRepository();

class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  Future<void> _openEditor(BuildContext context, WidgetRef ref, [BudgetStatus? existing]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _BudgetDialog(existing: existing),
    );
    if (saved == true && context.mounted) bumpDataVersion(ref);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, BudgetStatus s) async {
    final ok = await showConfirmDialog(context,
        title: 'Xóa ngân sách', content: 'Xóa ngân sách "${s.title}"?');
    if (!ok) return;
    try {
      await _budgetRepo.delete(s.budget.id!);
    } catch (e) {
      debugPrint('Xóa ngân sách lỗi: ${e.runtimeType}');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Không xóa được ngân sách. Vui lòng thử lại.')));
      }
      return;
    }
    if (context.mounted) bumpDataVersion(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final asyncData = ref.watch(budgetStatusProvider((now.year, now.month)));
    return Scaffold(
      appBar: AppBar(title: Text('Ngân sách tháng ${now.month}/${now.year}')),
      body: asyncData.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) {
          debugPrint('Tải ngân sách lỗi: ${e.runtimeType}');
          return const Center(child: Text('Không tải được ngân sách'));
        },
        data: (items) {
          if (items.isEmpty) {
            return const EmptyState(
              message: 'Chưa đặt ngân sách.\nBấm + để đặt hạn mức chi hằng tháng.',
              icon: Icons.savings_outlined,
            );
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              for (final s in items)
                _BudgetTile(
                  status: s,
                  onTap: () => _openEditor(context, ref, s),
                  onDelete: () => _delete(context, ref, s),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Hạn mức áp dụng mỗi tháng cho đến khi bạn sửa. Chi tiêu gồm cả thẻ tín dụng, '
                  'không tính chuyển tiền.',
                  style: TextStyle(
                      fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab_budgets',
        onPressed: () => _openEditor(context, ref),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _BudgetTile extends StatelessWidget {
  final BudgetStatus status;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  const _BudgetTile({required this.status, required this.onTap, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final color = budgetLevelColor(status.level);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    status.isTotal ? Icons.savings_outlined : iconFromString(status.categoryIcon),
                    size: 20,
                    color: status.isTotal ? null : colorFromHex(status.categoryColor),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(status.title,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  Text('${(status.ratio * 100).floor()}%',
                      style: TextStyle(fontWeight: FontWeight.bold, color: color)),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 20),
                    tooltip: 'Xóa',
                    onPressed: onDelete,
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: BudgetBar(ratio: status.ratio, level: status.level),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Text(
                  '${formatCurrency(status.spent)} / ${formatCurrency(status.budget.amount)}',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BudgetDialog extends StatefulWidget {
  final BudgetStatus? existing;
  const _BudgetDialog({this.existing});

  @override
  State<_BudgetDialog> createState() => _BudgetDialogState();
}

class _BudgetDialogState extends State<_BudgetDialog> {
  /// Giá trị giả đại diện cho ngân sách tổng (categoryId = NULL).
  static const _totalKey = -1;

  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _catRepo = CategoryRepository();
  List<Category> _categories = [];
  int _selected = _totalKey;
  bool _saving = false;

  bool get _editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _selected = e.budget.categoryId ?? _totalKey;
      _amountCtrl.text = ThousandsSeparatorFormatter.addDots(e.budget.amount.round().toString());
    }
    _loadCategories();
  }

  Future<void> _loadCategories() async {
    final cats = await _catRepo.getAll(type: 'expense');
    if (!mounted) return;
    setState(() => _categories = cats);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await _budgetRepo.upsert(
          _selected == _totalKey ? null : _selected, parseAmount(_amountCtrl.text));
    } catch (e) {
      debugPrint('Lưu ngân sách lỗi: ${e.runtimeType}');
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không lưu được ngân sách. Vui lòng thử lại.')));
      return;
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_editing ? 'Sửa ngân sách' : 'Đặt ngân sách'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<int>(
              initialValue: _selected,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Áp dụng cho'),
              items: [
                const DropdownMenuItem(value: _totalKey, child: Text('Tổng chi tiêu tháng')),
                for (final c in _categories) DropdownMenuItem(value: c.id, child: Text(c.name)),
              ],
              // Đổi danh mục của ngân sách đang sửa nghĩa là tạo ngân sách khác.
              onChanged: _editing ? null : (v) => setState(() => _selected = v ?? _totalKey),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              autofocus: true,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                ThousandsSeparatorFormatter(),
              ],
              decoration: const InputDecoration(labelText: 'Hạn mức / tháng *', suffixText: 'đ'),
              validator: (v) =>
                  parseAmount(v ?? '') <= 0 ? 'Nhập hạn mức lớn hơn 0' : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context, false),
            child: const Text('Hủy')),
        TextButton(onPressed: _saving ? null : _save, child: const Text('Lưu')),
      ],
    );
  }
}
