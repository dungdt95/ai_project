/// Bảng so sánh đơn giản dựng từ `compare_notes`: mỗi dòng là một hàng, các ô cách nhau bằng `|`.
/// Dòng phân cách kiểu Markdown (`---|---`) được bỏ qua; có thể có `|` ở đầu/cuối dòng.
///
/// Chỉ coi là bảng khi có ≥ 2 hàng, mỗi hàng ≥ 2 ô, mọi hàng cùng số ô và không ô nào rỗng;
/// ngược lại trả `null` (hiển thị dạng khung chữ).
List<List<String>>? parseCompareTable(String? notes) {
  if (notes == null) return null;
  final rows = <List<String>>[];
  for (final raw in notes.split(RegExp(r'\r?\n'))) {
    var line = raw.trim();
    if (line.isEmpty) continue;
    if (RegExp(r'^[\s|:\-]+$').hasMatch(line)) continue; // dòng phân cách
    if (line.startsWith('|')) line = line.substring(1);
    if (line.endsWith('|')) line = line.substring(0, line.length - 1);
    final cells = [for (final c in line.split('|')) c.trim()];
    rows.add(cells);
  }
  if (rows.length < 2) return null;
  final width = rows.first.length;
  if (width < 2) return null;
  for (final r in rows) {
    if (r.length != width || r.any((c) => c.isEmpty)) return null;
  }
  return rows;
}
