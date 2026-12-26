import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/result.dart';
import '../../data/data_providers.dart';
import '../../domain/items/item_preset_ranker.dart';
import '../../domain/models/item_preset.dart';
import '../bills/bills_provider.dart';

/// Danh sách món đặt sẵn tên và giá.
class ItemPresetsNotifier extends AsyncNotifier<List<ItemPreset>> {
  @override
  Future<List<ItemPreset>> build() async =>
      (await ref.watch(itemPresetRepositoryProvider).getAll()).valueOr(
        const [],
      );

  Future<Result<ItemPreset>> create({
    required String name,
    required int unitPrice,
  }) async {
    final result = await ref
        .read(itemPresetRepositoryProvider)
        .create(name: name, unitPrice: unitPrice);

    if (result.isOk) ref.invalidateSelf();
    return result;
  }

  Future<Result<ItemPreset>> save(
    ItemPreset preset, {
    required String name,
    required int unitPrice,
  }) async {
    final result = await ref
        .read(itemPresetRepositoryProvider)
        .update(preset, name: name, unitPrice: unitPrice);

    if (result.isOk) ref.invalidateSelf();
    return result;
  }

  Future<Result<void>> delete(String id) async {
    final result = await ref.read(itemPresetRepositoryProvider).delete(id);

    if (result.isOk) ref.invalidateSelf();
    return result;
  }

  /// Ghim hoặc bỏ ghim món hay ăn lên đầu danh sách.
  Future<Result<ItemPreset>> togglePinned(ItemPreset preset) async {
    final result = await ref
        .read(itemPresetRepositoryProvider)
        .togglePinned(preset);

    if (result.isOk) ref.invalidateSelf();
    return result;
  }

  /// Lưu nhanh một món vừa gõ tay trong lúc nhập hóa đơn.
  Future<Result<ItemPreset>> saveFromBill({
    required String name,
    required int unitPrice,
  }) async {
    final result = await ref
        .read(itemPresetRepositoryProvider)
        .saveFromBill(name: name, unitPrice: unitPrice);

    if (result.isOk) ref.invalidateSelf();
    return result;
  }
}

final itemPresetsProvider =
    AsyncNotifierProvider<ItemPresetsNotifier, List<ItemPreset>>(
      ItemPresetsNotifier.new,
    );

/// Tần suất gọi từng món (theo tên đã bỏ dấu) trên toàn bộ hóa đơn đã lưu.
///
/// Theo dõi `billListProvider` để tự làm mới mỗi khi hóa đơn thay đổi, nhưng
/// đọc thẳng từ DB để không bị ảnh hưởng bởi bộ lọc hay phân trang danh sách.
final itemPresetFrequenciesProvider = FutureProvider<Map<String, int>>((
  ref,
) async {
  ref.watch(billListProvider);
  return (await ref.watch(itemPresetRepositoryProvider).getUsageFrequencies())
      .valueOr(const <String, int>{});
});

/// Danh sách món có sẵn, ưu tiên món đã ghim sao và các món xuất hiện nhiều
/// nhất trong các hóa đơn gần đây lên đầu — giúp chọn món ăn trưa quen thuộc
/// chỉ trong 1 chạm.
final rankedItemPresetsProvider = Provider<List<ItemPreset>>((ref) {
  final presets = ref.watch(itemPresetsProvider).value ?? const <ItemPreset>[];
  if (presets.length <= 1) return presets;

  final freq =
      ref.watch(itemPresetFrequenciesProvider).value ?? const <String, int>{};
  return ItemPresetRanker.rank(presets, freq);
});
