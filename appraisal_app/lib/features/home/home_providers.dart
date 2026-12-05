import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/item_repository.dart';
import '../../data/providers.dart';
import '../../models/status_filter.dart';

class ItemFilterNotifier extends Notifier<ItemFilter> {
  @override
  ItemFilter build() => const ItemFilter();

  void setQuery(String query) => state = state.copyWith(query: query);

  void setCategory(String? categoryId) =>
      state = state.copyWith(categoryId: categoryId);

  void setFavoritesOnly(bool value) =>
      state = state.copyWith(favoritesOnly: value);

  void setStatus(StatusFilter? status) =>
      state = state.copyWith(status: status);

  void clear() => state = const ItemFilter();
}

final itemFilterProvider = NotifierProvider<ItemFilterNotifier, ItemFilter>(
  ItemFilterNotifier.new,
);

/// Danh sách hồ sơ theo bộ lọc; gọi `ref.invalidate` sau mỗi lần ghi DB.
final itemListProvider = FutureProvider.autoDispose<List<ItemSummary>>(
  (ref) => ref
      .watch(itemRepositoryProvider)
      .listItems(ref.watch(itemFilterProvider)),
  retry: noAutoRetry,
);
