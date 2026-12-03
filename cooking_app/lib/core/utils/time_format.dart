/// "mm:ss", hoặc "h:mm:ss" khi từ 1 giờ trở lên.
String formatClock(int totalSeconds) {
  final s = totalSeconds < 0 ? 0 : totalSeconds;
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
}

/// Nhãn thời lượng tiếng Việt: "30 giây", "5 phút", "1 phút 30 giây", "1 giờ 5 phút".
String formatDurationVi(int totalSeconds) {
  final s = totalSeconds < 0 ? 0 : totalSeconds;
  if (s < 60) return '$s giây';
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = s % 60;
  final parts = <String>[
    if (h > 0) '$h giờ',
    if (m > 0) '$m phút',
    if (sec > 0 && h == 0) '$sec giây',
  ];
  return parts.join(' ');
}

/// "03/12/2026 · 18:05" theo giờ địa phương (nhật ký bếp).
String formatDateTimeVi(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.day)}/${two(t.month)}/${t.year} · ${two(t.hour)}:${two(t.minute)}';
}
