/// `mm:ss`, hoặc `h:mm:ss` khi từ 1 giờ trở lên.
String formatClock(Duration d) {
  final s = d.isNegative ? 0 : d.inSeconds;
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
}

/// "1 giờ 05 phút" / "12 phút 30 giây" cho thời gian làm bài.
String formatDurationVi(int seconds) {
  final h = seconds ~/ 3600, m = (seconds % 3600) ~/ 60, s = seconds % 60;
  if (h > 0) return '$h giờ ${m.toString().padLeft(2, '0')} phút';
  if (m > 0) return '$m phút ${s.toString().padLeft(2, '0')} giây';
  return '$s giây';
}

/// `dd/MM/yyyy HH:mm` theo giờ địa phương từ epoch ms UTC.
String formatDateTime(int epochMs) {
  final d = DateTime.fromMillisecondsSinceEpoch(epochMs, isUtc: true).toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}
