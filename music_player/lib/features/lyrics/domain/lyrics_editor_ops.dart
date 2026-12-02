/// Các thao tác thuần Dart cho trình chỉnh sửa lời theo từng câu/đoạn.
/// Mọi hàm đều trả về danh sách mới (immutable) để dễ hỗ trợ Undo và unit test.

/// Chọn toàn bộ dải liên tục từ chỉ số nhỏ nhất đến lớn nhất trong [selected].
Set<int> expandRangeSelection(Set<int> selected, int length) {
  final valid = selected.where((i) => i >= 0 && i < length).toList()..sort();
  if (valid.length < 2) return valid.toSet();
  return {for (var i = valid.first; i <= valid.last; i++) i};
}

/// Lấy danh sách các câu đang chọn theo đúng thứ tự xuất hiện trong [lines].
List<String> copySelectedLines(List<String> lines, Set<int> selected) {
  final sorted = selected.where((i) => i >= 0 && i < lines.length).toList()
    ..sort();
  return [for (final i in sorted) lines[i]];
}

/// Dán [clipboard] vào vị trí [insertIndex] (0 = đầu danh sách, lines.length = cuối).
List<String> pasteLinesAt(
  List<String> lines,
  List<String> clipboard,
  int insertIndex,
) {
  if (clipboard.isEmpty) return [...lines];
  final at = insertIndex.clamp(0, lines.length);
  return [
    ...lines.sublist(0, at),
    ...clipboard,
    ...lines.sublist(at),
  ];
}

/// Nhân đôi các câu đang chọn ngay phía sau câu cuối cùng được chọn.
List<String> duplicateSelectedLines(List<String> lines, Set<int> selected) {
  final sorted = selected.where((i) => i >= 0 && i < lines.length).toList()
    ..sort();
  if (sorted.isEmpty) return [...lines];
  final copied = [for (final i in sorted) lines[i]];
  return pasteLinesAt(lines, copied, sorted.last + 1);
}

/// Xoá các câu có chỉ số trong [selected].
List<String> deleteSelectedLines(List<String> lines, Set<int> selected) {
  if (selected.isEmpty) return [...lines];
  return [
    for (var i = 0; i < lines.length; i++)
      if (!selected.contains(i)) lines[i],
  ];
}

/// Thay thế 1 câu tại [index] bằng 1 hoặc nhiều dòng (nếu người dùng nhấn Enter tách câu).
/// Nếu [newText] rỗng sau khi trim thì giữ nguyên.
List<String> editLineAt(List<String> lines, int index, String newText) {
  if (index < 0 || index >= lines.length) return [...lines];
  final parts = newText
      .split(RegExp(r'\r?\n'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  if (parts.isEmpty) return [...lines];
  return [
    ...lines.sublist(0, index),
    ...parts,
    ...lines.sublist(index + 1),
  ];
}

/// Di chuyển câu từ [oldIndex] tới [newIndex] (theo quy ước ReorderableListView.onReorder).
List<String> reorderLine(List<String> lines, int oldIndex, int newIndex) {
  if (oldIndex < 0 || oldIndex >= lines.length) return [...lines];
  var target = newIndex;
  if (target > oldIndex) target -= 1;
  target = target.clamp(0, lines.length - 1);
  if (oldIndex == target) return [...lines];
  final next = [...lines];
  final item = next.removeAt(oldIndex);
  next.insert(target, item);
  return next;
}
