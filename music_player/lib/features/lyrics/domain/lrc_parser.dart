/// Một dòng lời bài hát, có thể kèm hoặc không kèm mốc thời gian (LRC).
class LyricLine {
  const LyricLine({required this.text, this.time});

  final String text;
  final Duration? time;
}

/// Kết quả phân tích chuỗi lời bài hát (định dạng LRC hoặc lời thường).
class ParsedLyrics {
  const ParsedLyrics({required this.lines, required this.hasTimestamps});

  final List<LyricLine> lines;
  final bool hasTimestamps;
}

final _lrcTagRe = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');
final _metaTagRe = RegExp(r'^\[[a-zA-Z]+:.*\]$');

/// Phân tích chuỗi LRC chuẩn (`[mm:ss.xx] Câu hát`) hoặc lời thường.
/// Hỗ trợ nhiều mốc thời gian trên cùng 1 dòng (điệp khúc lặp) và tự sắp xếp theo thời gian.
ParsedLyrics parseLrc(String raw) {
  final synced = <LyricLine>[];
  final plain = <LyricLine>[];

  for (final rawLine in raw.split(RegExp(r'\r?\n'))) {
    final trimmed = rawLine.trim();
    if (trimmed.isEmpty) continue;

    final matches = _lrcTagRe.allMatches(trimmed).toList();
    if (matches.isEmpty) {
      if (_metaTagRe.hasMatch(trimmed)) continue;
      plain.add(LyricLine(text: trimmed));
      continue;
    }

    final text = trimmed.replaceAll(_lrcTagRe, '').trim();
    if (text.isEmpty) continue;

    for (final m in matches) {
      final min = int.parse(m.group(1)!);
      final sec = int.parse(m.group(2)!);
      final frac = m.group(3);
      final ms = frac == null
          ? 0
          : int.parse(frac.padRight(3, '0').substring(0, 3));
      synced.add(LyricLine(
        time: Duration(minutes: min, seconds: sec, milliseconds: ms),
        text: text,
      ));
    }
  }

  if (synced.isNotEmpty) {
    synced.sort((a, b) => a.time!.compareTo(b.time!));
    return ParsedLyrics(lines: synced, hasTimestamps: true);
  }
  return ParsedLyrics(lines: plain, hasTimestamps: false);
}

/// Xuất danh sách câu đã gắn mốc thời gian thành chuỗi `.lrc` chuẩn.
String formatLrc(List<LyricLine> lines) {
  final buf = StringBuffer();
  for (final line in lines) {
    final text = line.text.trim();
    if (text.isEmpty) continue;
    final t = line.time;
    if (t != null) {
      final totalMs = t.inMilliseconds < 0 ? 0 : t.inMilliseconds;
      final min = (totalMs ~/ 60000).toString().padLeft(2, '0');
      final sec = ((totalMs % 60000) ~/ 1000).toString().padLeft(2, '0');
      final cs = ((totalMs % 1000) ~/ 10).toString().padLeft(2, '0');
      buf.writeln('[$min:$sec.$cs] $text');
    } else {
      buf.writeln(text);
    }
  }
  return buf.toString().trimRight();
}

/// Tách lấy danh sách câu lời thuần (bỏ toàn bộ mốc thời gian và dòng trống)
/// để dùng cho chế độ lời thường hoặc màn hình Bắt nhịp tay (Tap-to-Sync).
List<String> extractPlainLines(String raw) {
  final out = <String>[];
  for (final rawLine in raw.split(RegExp(r'\r?\n'))) {
    final trimmed = rawLine.trim();
    if (trimmed.isEmpty) continue;
    if (_metaTagRe.hasMatch(trimmed) && !_lrcTagRe.hasMatch(trimmed)) continue;
    final clean = trimmed.replaceAll(_lrcTagRe, '').trim();
    if (clean.isNotEmpty) out.add(clean);
  }
  return out;
}

/// Tìm chỉ số câu đang hát tại [position] cộng với [offsetMs] (dương = lời chạy sớm hơn).
/// Trả -1 nếu chưa tới câu đầu tiên hoặc không có timestamp.
int activeLineIndex(List<LyricLine> lines, Duration position, {int offsetMs = 0}) {
  if (lines.isEmpty) return -1;
  final targetMs = position.inMilliseconds + offsetMs;
  var active = -1;
  for (var i = 0; i < lines.length; i++) {
    final t = lines[i].time;
    if (t == null) continue;
    if (t.inMilliseconds <= targetMs) {
      active = i;
    } else {
      break;
    }
  }
  return active;
}

/// Trả về độ lệch thời lượng (giây) giữa bài hát và bản LRC, hoặc null nếu thiếu thông tin.
int? durationDiffSeconds(int songDurationMs, int? lrcDurationSec) {
  if (songDurationMs <= 0 || lrcDurationSec == null || lrcDurationSec <= 0) {
    return null;
  }
  final songSec = (songDurationMs / 1000).round();
  return (songSec - lrcDurationSec).abs();
}

/// `true` khi thời lượng bài hát và bản LRC lệch quá [thresholdSec] giây (mặc định 5s).
bool isDurationMismatch(
  int songDurationMs,
  int? lrcDurationSec, {
  int thresholdSec = 5,
}) {
  final diff = durationDiffSeconds(songDurationMs, lrcDurationSec);
  return diff != null && diff > thresholdSec;
}
