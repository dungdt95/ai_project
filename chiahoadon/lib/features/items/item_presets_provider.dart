import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/result.dart';
import '../../core/utils/vn_text.dart';
import '../../data/data_providers.dart';
import '../../domain/models/item_preset.dart';
import '../bills/bills_provider.dart';

/// Danh sách món đặt sẵn tên và giá.
class ItemPresetsNotifier extends AsyncNotifier<List<ItemPreset>> {
  @override
  Future<List<ItemPreset>> build() async =>
      (await ref.watch(itemPresetRepositoryProvider).getAll()).valueOr(const []);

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

/// Danh sách món có sẵn, ưu tiên các món xuất hiện nhiều nhất trong các hóa
/// đơn gần đây lên đầu — giúp chọn món ăn trưa quen thuộc chỉ trong 1 chạm.
final rankedItemPresetsProvider = Provider<List<ItemPreset>>((ref) {
  final presets = ref.watch(itemPresetsProvider).value ?? const <ItemPreset>[];
  if (presets.length <= 1) return presets;

  final bills = ref.watch(billListProvider).value?.bills ?? const [];
  if (bills.isEmpty) return presets;

  final freq = <String, int>{};
  for (final bill in bills) {
    for (final item in bill.items) {
      final norm = VnText.normalize(item.name);
      freq[norm] = (freq[norm] ?? 0) + 1;
    }
  }
  if (freq.isEmpty) return presets;

  final sorted = [...presets]
    ..sort((a, b) {
      final byFreq = (freq[b.nameNorm] ?? 0).compareTo(freq[a.nameNorm] ?? 0);
      if (byFreq != 0) return byFreq;
      final byOrder = a.sortOrder.compareTo(b.sortOrder);
      if (byOrder != 0) return byOrder;
      return a.nameNorm.compareTo(b.nameNorm);
    });
  return sorted;
});
