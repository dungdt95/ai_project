import 'ai_validators.dart';
import 'analysis_modules.dart';
import 'check.dart';
import 'check_photo.dart';

/// Một dòng của dòng thời gian: lượt kiểm tra đã xong của hồ sơ (PLAN §4.8).
class TimelineEntry {
  const TimelineEntry({
    required this.checkId,
    required this.createdAt,
    this.statusLabel,
    this.trend,
    this.isReadable = true,
  });

  final String checkId;
  final int createdAt;

  /// Nhãn trạng thái/hạng của lần đó; null nếu không đủ dữ liệu.
  final String? statusLabel;

  /// Xu hướng so với lần trước; null ở lần đầu (không có so sánh).
  final ComparisonTrend? trend;

  /// false khi kết quả đã lưu hỏng.
  final bool isReadable;
}

/// Dòng thời gian từ các lượt kiểm tra `done`, cũ → mới (đúng thứ tự thời gian).
List<TimelineEntry> buildTimeline(Iterable<Check> checks) {
  final done = [
    for (final c in checks)
      if (c.state == CheckState.done) c,
  ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  return [
    for (final c in done)
      () {
        final json = c.resultJson;
        if (json == null) {
          return TimelineEntry(checkId: c.id, createdAt: c.createdAt);
        }
        try {
          final r = parseAnalysis(json);
          return TimelineEntry(
            checkId: c.id,
            createdAt: c.createdAt,
            statusLabel: r.statusLabel,
            trend: r.comparison?.trend,
          );
        } on FormatException {
          return TimelineEntry(
            checkId: c.id,
            createdAt: c.createdAt,
            isReadable: false,
          );
        }
      }(),
  ];
}

/// Ảnh của cùng một ô ở một lần kiểm tra.
class SlotPhoto {
  const SlotPhoto({required this.photo, required this.checkCreatedAt});

  final CheckPhoto photo;
  final int checkCreatedAt;
}

/// Ảnh của ô [slotId] qua các lần kiểm tra (chỉ lần đã xong), cũ → mới.
List<SlotPhoto> slotHistory(
  String slotId, {
  required Iterable<Check> checks,
  required Iterable<CheckPhoto> photos,
}) {
  final dates = {
    for (final c in checks)
      if (c.state == CheckState.done) c.id: c.createdAt,
  };
  final out = [
    for (final p in photos)
      if (p.slotId == slotId && dates.containsKey(p.checkId))
        SlotPhoto(photo: p, checkCreatedAt: dates[p.checkId] ?? 0),
  ]..sort((a, b) => a.checkCreatedAt.compareTo(b.checkCreatedAt));
  return out;
}
