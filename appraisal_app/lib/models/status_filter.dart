/// Bộ lọc trạng thái ở trang chủ (PLAN §5), dựa trên nhãn `items.status_label`.
enum StatusFilter {
  urgent('Khẩn cấp'),
  problem('Cần chú ý'),
  healthy('Ổn'),
  insufficient('Không đủ dữ liệu'),
  draft('Nháp');

  const StatusFilter(this.label);
  final String label;

  /// [statusLabel] là nhãn đã lưu ("Khẩn cấp", "Hạng B · Có vẻ thật"…); [isDraft] =
  /// hồ sơ chưa có lần kiểm tra nào hoàn tất. Mức cao nhất thắng:
  /// Khẩn cấp > Cần chú ý > Ổn.
  bool matches({String? statusLabel, required bool isDraft}) {
    if (this == draft) return isDraft;
    if (isDraft) return false;
    final tier = _tierOf(statusLabel);
    return switch (this) {
      urgent => tier == _Tier.urgent,
      problem => tier == _Tier.problem,
      healthy => tier == _Tier.healthy,
      insufficient => tier == _Tier.none,
      draft => false,
    };
  }
}

enum _Tier { urgent, problem, healthy, none }

_Tier _tierOf(String? label) {
  final l = label?.trim().toLowerCase() ?? '';
  if (l.isEmpty) return _Tier.none;
  // Khẩn cấp chỉ là sức khoẻ urgent/critical (nhãn "Khẩn cấp").
  if (l.contains('khẩn cấp')) return _Tier.urgent;
  if (l.contains('có vấn đề') ||
      l.contains('cần chú ý') ||
      l.contains('nghi vấn') ||
      l.contains('giả') ||
      l.contains('hạng d') ||
      l.contains('hạng e')) {
    return _Tier.problem;
  }
  if (l.contains('khoẻ') ||
      l.contains('thật') ||
      l.contains('hạng a') ||
      l.contains('hạng b') ||
      l.contains('hạng c')) {
    return _Tier.healthy;
  }
  return _Tier.none;
}
