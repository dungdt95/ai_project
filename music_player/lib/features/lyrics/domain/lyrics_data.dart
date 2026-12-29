/// Dữ liệu lời bài hát lưu offline trong Hive (`HiveBoxes.lyrics`, key = `song.id`).
class LyricsEntry {
  const LyricsEntry({
    required this.raw,
    this.offsetMs = 0,
    this.useSynced = true,
    this.source = 'manual',
    this.lrcDurationSec,
    this.updatedAtMs,
  });

  final String raw;

  /// Độ lệch thời gian (ms): dương = lời chạy sớm hơn, âm = lời chạy trễ hơn.
  final int offsetMs;

  /// `false` = người dùng chọn hiển thị dạng lời thường (cuộn tay) dù có timestamp.
  final bool useSynced;

  /// Nguồn lời: `lrclib`, `tap_sync`, `manual`.
  final String source;

  /// Thời lượng bản LRC gốc (giây) để cảnh báo khi lệch thời lượng với file nhạc.
  final int? lrcDurationSec;

  /// Thời điểm cập nhật (epoch ms) dùng để ưu tiên khi đồng bộ 2 chiều.
  final int? updatedAtMs;

  LyricsEntry copyWith({
    String? raw,
    int? offsetMs,
    bool? useSynced,
    String? source,
    int? lrcDurationSec,
    bool clearLrcDuration = false,
    int? updatedAtMs,
  }) =>
      LyricsEntry(
        raw: raw ?? this.raw,
        offsetMs: offsetMs ?? this.offsetMs,
        useSynced: useSynced ?? this.useSynced,
        source: source ?? this.source,
        lrcDurationSec:
            clearLrcDuration ? null : (lrcDurationSec ?? this.lrcDurationSec),
        updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      );

  Map<String, dynamic> toMap() => {
        'raw': raw,
        'offsetMs': offsetMs,
        'useSynced': useSynced,
        'source': source,
        if (lrcDurationSec != null) 'lrcDurationSec': lrcDurationSec,
        if (updatedAtMs != null) 'updatedAtMs': updatedAtMs,
      };

  static LyricsEntry? fromMap(Object? rawData) {
    if (rawData is! Map) return null;
    final raw = rawData['raw'];
    if (raw is! String || raw.trim().isEmpty) return null;
    final offset = rawData['offsetMs'];
    final synced = rawData['useSynced'];
    final source = rawData['source'];
    final dur = rawData['lrcDurationSec'];
    final updated = rawData['updatedAtMs'];
    return LyricsEntry(
      raw: raw,
      offsetMs: offset is int ? offset : 0,
      useSynced: synced is bool ? synced : true,
      source: source is String ? source : 'manual',
      lrcDurationSec: dur is int ? dur : null,
      updatedAtMs: updated is int ? updated : null,
    );
  }
}
