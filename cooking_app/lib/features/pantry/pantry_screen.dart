import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/grocery_category.dart';
import '../../data/pantry_providers.dart';
import '../../data/providers.dart';
import '../../models/pantry_item.dart';
import '../shared_states.dart';
import 'expiry_badge.dart';
import 'pantry_add_card.dart';
import 'pantry_item_dialog.dart';
import 'pantry_suggestions_tab.dart';

/// Tab Tủ lạnh: đồ đang có (kèm hạn dùng) và gợi ý món nấu được.
class PantryScreen extends StatelessWidget {
  const PantryScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Tủ lạnh'),
        actions: [
          IconButton(
            tooltip: 'Quét bằng AI',
            icon: const Icon(Icons.photo_camera),
            onPressed: () => context.push('/scan'),
          ),
        ],
        bottom: const TabBar(
          tabs: [
            Tab(text: 'Đồ trong tủ'),
            Tab(text: 'Gợi ý món'),
          ],
        ),
      ),
      body: const TabBarView(children: [_PantryList(), PantrySuggestionsTab()]),
    ),
  );
}

class _PantryList extends ConsumerWidget {
  const _PantryList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(pantryItemsProvider);
    return items.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: 'Không tải được tủ lạnh.',
        onRetry: () => ref.invalidate(pantryItemsProvider),
      ),
      data: (list) => ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const PantryAddCard(),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: EmptyView(
                message: 'Tủ lạnh đang trống.\nThêm đồ ở trên hoặc quét ảnh bằng AI.',
                icon: Icons.kitchen_outlined,
              ),
            ),
          for (final c in GroceryCategory.values)
            ..._group(context, ref, c, [
              for (final i in list)
                if (i.category == c) i,
            ]),
        ],
      ),
    );
  }

  List<Widget> _group(
    BuildContext context,
    WidgetRef ref,
    GroceryCategory category,
    List<PantryItem> items,
  ) {
    if (items.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text(
          category.label,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      for (final item in items) _PantryTile(item: item),
    ];
  }
}

enum _ItemAction { edit, used, delete }

class _PantryTile extends ConsumerWidget {
  const _PantryTile({required this.item});

  final PantryItem item;

  String get _amount {
    final q = item.quantity;
    if (q == null) return item.unit;
    final n = q == q.roundToDouble() ? q.toInt().toString() : q.toString();
    return item.unit.isEmpty ? n : '$n ${item.unit}';
  }

  Future<void> _onAction(
    BuildContext context,
    WidgetRef ref,
    _ItemAction action,
  ) async {
    final notifier = ref.read(pantryItemsProvider.notifier);
    switch (action) {
      case _ItemAction.edit:
        final edited = await showPantryItemDialog(
          context,
          item,
          ref.read(clockProvider).now(),
        );
        if (edited != null) await notifier.edit(edited);
      case _ItemAction.used:
      case _ItemAction.delete:
        await notifier.remove(item.id);
        if (!context.mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                action == _ItemAction.used
                    ? 'Đã dùng hết ${item.name}'
                    : 'Đã xoá ${item.name}',
              ),
            ),
          );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider).now();
    final amount = _amount;
    return ListTile(
      title: Text(item.name),
      subtitle: Row(
        children: [
          if (amount.isNotEmpty) ...[Text(amount), const SizedBox(width: 12)],
          Flexible(
            child: ExpiryBadge(expiresAtMs: item.expiresAtMs, now: now),
          ),
        ],
      ),
      trailing: PopupMenuButton<_ItemAction>(
        tooltip: 'Tuỳ chọn cho ${item.name}',
        onSelected: (a) => _onAction(context, ref, a),
        itemBuilder: (_) => const [
          PopupMenuItem(value: _ItemAction.edit, child: Text('Sửa')),
          PopupMenuItem(value: _ItemAction.used, child: Text('Đã dùng hết')),
          PopupMenuItem(value: _ItemAction.delete, child: Text('Xoá')),
        ],
      ),
    );
  }
}
