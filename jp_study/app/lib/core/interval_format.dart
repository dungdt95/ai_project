/// Khoảng thời gian dự kiến hiện trên nút đánh giá: "10 phút", "3 ngày"…
String formatInterval(Duration d) {
  final minutes = d.inMinutes;
  if (minutes < 1) return '< 1 phút';
  if (minutes < 60) return '$minutes phút';
  if (d.inHours < 24) return '${d.inHours} giờ';
  final days = d.inDays;
  if (days < 30) return '$days ngày';
  if (days < 365) return '${(days / 30).round()} tháng';
  return '${(days / 365).toStringAsFixed(1).replaceAll('.', ',')} năm';
}
