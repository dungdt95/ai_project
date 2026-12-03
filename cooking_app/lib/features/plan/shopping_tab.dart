import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/grocery_category.dart';
import '../../core/utils/week_dates.dart';
import '../../data/pantry_providers.dart';
import '../../data/plan_providers.dart';
import '../../data/providers.dart';
import '../../models/pantry_item.dart';
import '../../models/shopping_item.dart';
import '../../models/shopping_list_builder.dart';
import '../../models/shopping_text.dart';
import '../shared_states.dart';

enum _Menu { clearChecked, clearAll }

/// Tab "Đi chợ": tạo từ thực đơn, thêm tay, tick, chia sẻ, "Đã mua xong".
class ShoppingTab extends ConsumerStatefulWidget {
  const ShoppingTab({super.key});

  @override
  ConsumerState<ShoppingTab> createState() => _ShoppingTabState();
}

class _ShoppingTabState extends ConsumerState<ShoppingTab> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _generate() async {
    final now = ref.read(clockProvider).now();
    final monday = mondayOf(now);
    final range = await showDateRangePicker(
      context: context,
      initialDateRange: DateTimeRange(start: monday, end: addDays(monday, 6)),
      firstDate: addDays(monday, -60),
      lastDate: addDays(monday, 365),
      helpText: 'Chọn các ngày cần đi chợ',
      saveText: 'Tạo danh sách',
    );
    if (range == null || !mounted) return;
    try {
      final n = await ref
          .read(shoppingItemsProvider.notifier)
          .generate(range.start, range.end);
      _toast(
        n == 0
            ? 'Khoảng ngày này chưa có món nào trong thực đơn.'
            : 'Đã tạo $n dòng từ thực đơn.',
      );
    } on Object {
      if (mounted) _toast('Không tạo được danh sách. Hãy thử lại.');
    }
  }

  Future<void> _addManual() async {
    final text = _name.text;
    if (text.trim().isEmpty) return;
    _name.clear();
    await ref.read(shoppingItemsProvider.notifier).addManual(text);
  }

  Future<void> _share(List<ShoppingItem> items, List<PantryItem> pantry) async {
    final now = ref.read(clockProvider).now();
    final text = buildShoppingShareText(
      items,
      inPantry: (i) => isInPantry(i.name, pantry, now),
    );
    if (text.isEmpty) {
      _toast('Không còn gì cần mua để chia sẻ.');
      return;
    }
    try {
      await ref
          .read(shareServiceProvider)
          .shareText(text, subject: 'Danh sách đi chợ');
    } on Object {
      if (mounted) _toast('Không mở được trình chia sẻ.');
    }
  }

  Future<void> _finish(List<ShoppingItem> items) async {
    if (!items.any((i) => i.checked)) {
      _toast('Hãy tick các món đã mua trước.');
      return;
    }
    final choice = await showDialog<bool?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đã mua xong'),
        content: const Text(
          'Thêm các món đã tick vào tủ lạnh? Các dòng này sẽ được xoá khỏi '
          'danh sách đi chợ.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Huỷ'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Không thêm'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Thêm vào tủ lạnh'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    try {
      final r = await ref
          .read(shoppingItemsProvider.notifier)
          .finish(addToPantry: choice);
      if (!mounted) return;
      _toast(
        r == null
            ? 'Đã xoá các món đã mua.'
            : 'Đã thêm ${r.added} món vào tủ lạnh'
                  '${r.skipped > 0 ? ' (${r.skipped} món đã có sẵn)' : ''}.',
      );
    } on Object {
      if (mounted) _toast('Không cập nhật được. Hãy thử lại.');
    }
  }

  Future<void> _confirmClearAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá hết danh sách?'),
        content: const Text('Toàn bộ các dòng đi chợ sẽ bị xoá.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Huỷ'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xoá hết'),
          ),
        ],
      ),
    );
    if (ok == true) await ref.read(shoppingItemsProvider.notifier).clearAll();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(shoppingItemsProvider);
    final pantry = ref.watch(pantryItemsProvider).value ?? const <PantryItem>[];
    final now = ref.watch(clockProvider).now();
    final items = async.value ?? const <ShoppingItem>[];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _generate,
                  icon: const Icon(Icons.shopping_cart_outlined),
                  label: const Text('Tạo từ thực đơn'),
                ),
              ),
              IconButton(
                tooltip: 'Chia sẻ danh sách',
                onPressed: () => _share(items, pantry),
                icon: const Icon(Icons.share),
              ),
              IconButton(
                tooltip: 'Đã mua xong',
                onPressed: () => _finish(items),
                icon: const Icon(Icons.done_all),
              ),
              PopupMenuButton<_Menu>(
                tooltip: 'Thêm',
                onSelected: (m) => switch (m) {
                  _Menu.clearChecked =>
                    ref.read(shoppingItemsProvider.notifier).clearChecked(),
                  _Menu.clearAll => _confirmClearAll(),
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: _Menu.clearChecked,
                    child: Text('Xoá các dòng đã tick'),
                  ),
                  PopupMenuItem(
                    value: _Menu.clearAll,
                    child: Text('Xoá hết danh sách'),
                  ),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _name,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _addManual(),
                  decoration: const InputDecoration(
                    hintText: 'Thêm món cần mua (ví dụ: bột giặt)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              IconButton.filled(
                tooltip: 'Thêm dòng',
                onPressed: _addManual,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ),
        Expanded(
          child: async.when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorView(
              message: 'Không tải được danh sách đi chợ.',
              onRetry: () => ref.invalidate(shoppingItemsProvider),
            ),
            data: (list) {
              if (list.isEmpty) {
                return const EmptyView(
                  message: 'Danh sách đi chợ trống.\nBấm "Tạo từ thực đơn" hoặc tự thêm dòng.',
                  icon: Icons.shopping_basket_outlined,
                );
              }
              return ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  for (final c in GroceryCategory.values)
                    ..._group(context, c, list, pantry, now),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  List<Widget> _group(
    BuildContext context,
    GroceryCategory category,
    List<ShoppingItem> all,
    List<PantryItem> pantry,
    DateTime now,
  ) {
    final rows = [
      for (final i in all)
        if (i.category == category) (i, isInPantry(i.name, pantry, now)),
    ];
    if (rows.isEmpty) return const [];
    // Đã có sẵn trong tủ xuống cuối nhóm (giữ thứ tự gốc trong mỗi phần).
    rows.sort((a, b) => a.$2 == b.$2 ? 0 : (a.$2 ? 1 : -1));
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Text(
          category.label,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      for (final (item, inPantry) in rows)
        _ItemTile(item: item, inPantry: inPantry),
    ];
  }
}

class _ItemTile extends ConsumerWidget {
  const _ItemTile({required this.item, required this.inPantry});

  final ShoppingItem item;
  final bool inPantry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dim = inPantry && !item.checked;
    return Opacity(
      opacity: dim || item.checked ? 0.55 : 1,
      child: CheckboxListTile(
        controlAffinity: ListTileControlAffinity.leading,
        value: item.checked,
        onChanged: (v) => ref
            .read(shoppingItemsProvider.notifier)
            .setChecked(item.id, v ?? false),
        title: Text(
          item.name,
          style: TextStyle(
            decoration: item.checked ? TextDecoration.lineThrough : null,
          ),
        ),
        subtitle: inPantry ? const Text('Tủ lạnh có sẵn') : null,
        secondary: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              shoppingAmountText(item.quantity, item.unit),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            IconButton(
              tooltip: 'Xoá ${item.name}',
              onPressed: () =>
                  ref.read(shoppingItemsProvider.notifier).remove(item.id),
              icon: const Icon(Icons.close, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}
