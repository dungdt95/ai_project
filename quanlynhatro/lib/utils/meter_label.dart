/// Nhãn dán trên công tơ (vd `T2-1`) <-> phòng. Thuần Dart, có unit test.
library;

/// Chuẩn hóa nhãn để so khớp: bỏ mọi khoảng trắng, đổi các dấu gạch
/// khác về `-`, viết hoa. `T2 - 2` -> `T2-2`. Trả `''` nếu null/rỗng.
String normalizeMeterLabel(String? raw) {
  if (raw == null) return '';
  return raw
      .replaceAll(RegExp(r'\s+'), '')
      .replaceAll(RegExp(r'[‐-―−_]'), '-')
      .toUpperCase();
}

/// Gợi ý nhãn từ số phòng dạng `{tầng}0{n}`: `201` -> `T2-1`,
/// riêng `101` -> `T1`. Không khớp dạng này -> null.
/// Chỉ là GỢI Ý ban đầu (chủ nhà sửa tay được, vd 601 thực tế là `T6-2`).
String? suggestMeterLabel(String? roomNumber) {
  final m = RegExp(r'^([1-9])0([1-9])$').firstMatch((roomNumber ?? '').trim());
  if (m == null) return null;
  final floor = m.group(1)!;
  final n = m.group(2)!;
  if (floor == '1' && n == '1') return 'T1';
  return 'T$floor-$n';
}

/// Tìm phòng có `meterLabel` (đã chuẩn hóa) trùng nhãn đọc được.
/// Trả null nếu không có hoặc có nhiều hơn một phòng trùng (mơ hồ).
T? matchRoomByLabel<T>(
  String? label,
  Iterable<T> rooms,
  String? Function(T room) labelOf,
) {
  final key = normalizeMeterLabel(label);
  if (key.isEmpty) return null;
  final found = rooms.where((r) => normalizeMeterLabel(labelOf(r)) == key);
  return found.length == 1 ? found.first : null;
}
