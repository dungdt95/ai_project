import 'review_service.dart';

/// Chọn/sắp thẻ cho một phiên ôn (thuần, M6.6). Không ghi DB, không đổi lịch.

const _msPerDay = 86400000;
const quickSessionSize = 8;
const defaultSessionChunk = 20;

/// Trên ngưỡng này Home mới hiện "Phiên 1/N" (tránh con số đáng sợ).
const sessionCountThreshold = 60;
const defaultCardDurationMs = 12000;
const maxCardDurationMs = 60000;

/// Độ trễ so với độ bền trí nhớ: (now − due) / max(stability ngày, 1). Càng lớn càng sắp quên.
double overdueRatio(ReviewEntry e, int nowMs) {
  final days = (nowMs - e.state.dueAt) / _msPerDay;
  final stability = e.state.stability < 1 ? 1.0 : e.state.stability;
  return days / stability;
}

/// Thẻ đến hạn theo overdueRatio giảm dần, hoà thì `due_at` tăng dần, rồi `uid`.
List<ReviewEntry> prioritizeDue(Iterable<ReviewEntry> due, int nowMs) {
  final list = due.toList();
  list.sort((a, b) {
    final r = overdueRatio(b, nowMs).compareTo(overdueRatio(a, nowMs));
    if (r != 0) return r;
    final d = a.state.dueAt.compareTo(b.state.dueAt);
    return d != 0 ? d : a.uid.compareTo(b.uid);
  });
  return list;
}

/// Thẻ cho phiên: đến hạn (đã ưu tiên) rồi thẻ mới; cắt còn [limit] nếu có.
List<ReviewEntry> selectSession(ReviewQueue q, int nowMs, {int? limit}) {
  final all = [...prioritizeDue(q.due, nowMs), ...q.fresh];
  return limit == null || limit >= all.length ? all : all.sublist(0, limit < 0 ? 0 : limit);
}

/// Số phiên cần để hết [total] thẻ.
int sessionCount(int total, int chunk) => chunk <= 0 || total <= 0 ? 0 : (total + chunk - 1) ~/ chunk;

/// Thời gian mỗi thẻ (ms) = trung vị các lượt gần nhất (bỏ 0, cắt trần 60 s); mặc định 12 s khi chưa có log.
int medianCardDurationMs(Iterable<int> durationsMs) {
  final v = [
    for (final d in durationsMs)
      if (d > 0) d > maxCardDurationMs ? maxCardDurationMs : d,
  ]..sort();
  if (v.isEmpty) return defaultCardDurationMs;
  final mid = v.length ~/ 2;
  return v.length.isOdd ? v[mid] : ((v[mid - 1] + v[mid]) / 2).round();
}

/// Ước tính số phút (làm tròn lên, tối thiểu 1 khi có thẻ).
int estimateMinutes(int cards, int cardDurationMs) =>
    cards <= 0 ? 0 : ((cards * cardDurationMs) / 60000).ceil().clamp(1, 1 << 30);
