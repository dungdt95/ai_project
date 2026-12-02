/// Dữ liệu lời bài hát lưu offline trong Hive (`HiveBoxes.lyrics`, key = `song.id`).
class LyricsEntry {
  const LyricsEntry({
    required this.raw,
    this.offsetMs = 0,
    this.useSynced = true,
    this.source = 'manual',
    this.lrcDurationSec,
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

  LyricsEntry copyWith({
    String? raw,
    int? offsetMs,
    bool? useSynced,
    String? source,
    int? lrcDurationSec,
    bool clearLrcDuration = false,
  }) =>
      LyricsEntry(
        raw: raw ?? this.raw,
        offsetMs: offsetMs ?? this.offsetMs,
        useSynced: useSynced ?? this.useSynced,
        source: source ?? this.source,
        lrcDurationSec:
            clearLrcDuration ? null : (lrcDurationSec ?? this.lrcDurationSec),
      );

  Map<String, dynamic> toMap() => {
        'raw': raw,
        'offsetMs': offsetMs,
        'useSynced': useSynced,
        'source': source,
        if (lrcDurationSec != null) 'lrcDurationSec': lrcDurationSec,
      };

  static LyricsEntry? fromMap(Object? rawData) {
    if (rawData is! Map) return null;
    final raw = rawData['raw'];
    if (raw is! String || raw.trim().isEmpty) return null;
    final offset = rawData['offsetMs'];
    final synced = rawData['useSynced'];
    final source = rawData['source'];
    final dur = rawData['lrcDurationSec'];
    return LyricsEntry(
      raw: raw,
      offsetMs: offset is int ? offset : 0,
      useSynced: synced is bool ? synced : true,
      source: source is String ? source : 'manual',
      lrcDurationSec: dur is int ? dur : null,
    );
  }
}
