import '../../core/utils/vn_text.dart';
import '../models/bill.dart';
import '../models/item_preset.dart';

/// Sắp xếp danh sách món có sẵn theo mức độ ưu tiên: món đã ghim sao lên đầu,
/// sau đó đến tần suất gọi nhiều nhất trong lịch sử hóa đơn.
class ItemPresetRanker {
  const ItemPresetRanker._();

  /// Đếm tổng số phần (`weightNum`, mặc định 1 nếu `participants` rỗng) theo
  /// tên đã bỏ dấu trên các hóa đơn [bills].
  static Map<String, int> countFrequencies(Iterable<Bill> bills) {
    final freq = <String, int>{};
    for (final bill in bills) {
      for (final item in bill.items) {
        final norm = VnText.normalize(item.name);
        if (norm.isEmpty) continue;
        final portions = item.participants.isEmpty
            ? 1
            : item.participants.fold<int>(0, (sum, p) => sum + p.weightNum);
        freq[norm] = (freq[norm] ?? 0) + portions;
      }
    }
    return freq;
  }

  /// Sắp xếp [presets]:
  /// 1. `isPinned == true` luôn lên đầu.
  /// 2. Cùng nhóm ghim: [frequencyByNameNorm] giảm dần.
  /// 3. Hòa: `sortOrder` tăng dần, rồi `nameNorm` tăng dần.
  static List<ItemPreset> rank(
    List<ItemPreset> presets,
    Map<String, int> frequencyByNameNorm,
  ) {
    if (presets.length <= 1) return presets;

    final sorted = [...presets]
      ..sort((a, b) {
        if (a.isPinned != b.isPinned) {
          return a.isPinned ? -1 : 1;
        }
        final byFreq = (frequencyByNameNorm[b.nameNorm] ?? 0).compareTo(
          frequencyByNameNorm[a.nameNorm] ?? 0,
        );
        if (byFreq != 0) return byFreq;
        final byOrder = a.sortOrder.compareTo(b.sortOrder);
        if (byOrder != 0) return byOrder;
        return a.nameNorm.compareTo(b.nameNorm);
      });
    return sorted;
  }
}
