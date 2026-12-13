import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../data/item_repository.dart';
import '../../data/providers.dart';
import '../../models/category.dart';
import '../../models/status_filter.dart';
import '../../services/app_update_service.dart';
import '../shared/category_icons.dart';
import '../shared/error_view.dart';
import 'home_providers.dart';
import 'item_card.dart';

/// Trang chủ "Hồ sơ": lưới thẻ + tìm kiếm bỏ dấu + lọc danh mục / yêu thích.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late final TextEditingController _search = TextEditingController(
    text: ref.read(itemFilterProvider).query,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      AppUpdateService.checkAndPrompt(context);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(ItemSummary s) {
    final check = s.latestCheck;
    if (check == null) return;
    // Nháp / đang phân tích / lỗi quay lại màn chụp; đã xong mới vào hồ sơ.
    context.push(
      check.isDraftLike
          ? AppRoutes.capture(check.id)
          : AppRoutes.item(s.item.id),
    );
  }

  Future<void> _actions(ItemSummary s, String title) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: const Text('Chọn thao tác'),
            ),
            ListTile(
              leading: Icon(s.item.isFavorite ? Icons.star : Icons.star_border),
              title: Text(s.item.isFavorite ? 'Bỏ yêu thích' : 'Yêu thích'),
              onTap: () => Navigator.pop(ctx, 'favorite'),
            ),
            ListTile(
              leading: Icon(
                Icons.delete_outline,
                color: Theme.of(ctx).colorScheme.error,
              ),
              title: const Text('Xoá hồ sơ'),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'favorite') {
      await _guard(() async {
        await ref
            .read(itemRepositoryProvider)
            .setFavorite(s.item.id, !s.item.isFavorite);
        ref.invalidate(itemListProvider);
      }, 'Không cập nhật được hồ sơ.');
    } else if (action == 'delete') {
      await _confirmDelete(s, title);
    }
  }

  Future<void> _confirmDelete(ItemSummary s, String title) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá hồ sơ?'),
        content: Text(
          '"$title" cùng toàn bộ ảnh và kết quả sẽ bị xoá vĩnh viễn khỏi máy.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Huỷ'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _guard(() async {
      try {
        await ref.read(itemRepositoryProvider).deleteItem(s.item.id);
      } finally {
        // DB có thể đã xoá dù bước sau lỗi: luôn tải lại để không hiện hồ sơ ma.
        ref.invalidate(itemListProvider);
      }
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Đã xoá hồ sơ.')));
      }
    }, 'Không xoá được hồ sơ. Hãy thử lại.');
  }

  Future<void> _guard(Future<void> Function() body, String failMessage) async {
    try {
      await body();
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyError(e, fallback: failMessage))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filter = ref.watch(itemFilterProvider);
    final catalog = ref.watch(categoryCatalogProvider).value;
    final items = ref.watch(itemListProvider);

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text('Hồ sơ', style: theme.textTheme.headlineSmall),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              key: const Key('search_field'),
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Tìm theo tên, giống, thẻ…',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                border: const OutlineInputBorder(),
                suffixIcon: filter.query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Xoá từ khoá',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _search.clear();
                          ref.read(itemFilterProvider.notifier).setQuery('');
                        },
                      ),
              ),
              onChanged: ref.read(itemFilterProvider.notifier).setQuery,
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                FilterChip(
                  avatar: const Icon(Icons.star_border, size: 18),
                  label: const Text('Yêu thích'),
                  selected: filter.favoritesOnly,
                  onSelected: ref
                      .read(itemFilterProvider.notifier)
                      .setFavoritesOnly,
                ),
                for (final c in catalog?.categories ?? const <Category>[]) ...[
                  const SizedBox(width: 8),
                  FilterChip(
                    avatar: Icon(categoryIcon(c.icon), size: 18),
                    label: Text(c.name),
                    selected: filter.categoryId == c.id,
                    onSelected: (v) => ref
                        .read(itemFilterProvider.notifier)
                        .setCategory(v ? c.id : null),
                  ),
                ],
              ],
            ),
          ),
          SingleChildScrollView(
            key: const Key('status_filters'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Row(
              children: [
                for (final st in StatusFilter.values) ...[
                  if (st != StatusFilter.values.first) const SizedBox(width: 8),
                  FilterChip(
                    key: Key('status_${st.name}'),
                    label: Text(st.label),
                    selected: filter.status == st,
                    onSelected: (v) => ref
                        .read(itemFilterProvider.notifier)
                        .setStatus(v ? st : null),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: items.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => ErrorView(
                message: friendlyError(
                  e,
                  fallback: 'Không tải được danh sách hồ sơ.',
                ),
                onRetry: () => ref.invalidate(itemListProvider),
              ),
              data: (list) {
                if (list.isEmpty) {
                  return _EmptyView(
                    filtered: !filter.isEmpty,
                    onClear: () {
                      _search.clear();
                      ref.read(itemFilterProvider.notifier).clear();
                    },
                  );
                }
                return GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 220,
                    mainAxisExtent: 220,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final s = list[i];
                    if (s.isBroken) {
                      return BrokenItemCard(
                        key: Key('item_${s.item.id}'),
                        message: s.errorMessage ?? '',
                        onDelete: () =>
                            _confirmDelete(s, 'Hồ sơ bị lỗi dữ liệu'),
                      );
                    }
                    final cat = catalog?.byId(s.item.categoryId);
                    final title = itemDisplayTitle(s, cat?.name);
                    return ItemCard(
                      key: Key('item_${s.item.id}'),
                      summary: s,
                      title: title,
                      categoryIcon: categoryIcon(cat?.icon ?? ''),
                      onTap: () => _open(s),
                      onMenu: () => _actions(s, title),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView({required this.filtered, required this.onClear});

  final bool filtered;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              filtered ? Icons.search_off : Icons.add_a_photo_outlined,
              size: 56,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              filtered ? 'Không tìm thấy hồ sơ phù hợp' : 'Chưa có hồ sơ nào',
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              filtered
                  ? 'Thử đổi từ khoá hoặc bỏ bớt bộ lọc.'
                  : 'Bấm "Kiểm tra mới" để chụp cây cảnh, thú cưng, quần áo '
                        'hay đồ vật. Mỗi hồ sơ lưu lại các lần kiểm tra để bạn theo dõi.',
              textAlign: TextAlign.center,
            ),
            if (filtered) ...[
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: onClear,
                child: const Text('Xoá bộ lọc'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
