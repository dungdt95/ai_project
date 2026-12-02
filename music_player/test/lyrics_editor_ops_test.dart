import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/features/lyrics/domain/lyrics_editor_ops.dart';

void main() {
  const sample = ['Câu 1', 'Câu 2', 'Câu 3', 'Câu 4', 'Câu 5'];

  test('expandRangeSelection chọn toàn bộ đoạn từ đầu đến cuối', () {
    expect(expandRangeSelection({1, 4}, sample.length), {1, 2, 3, 4});
    expect(expandRangeSelection({2}, sample.length), {2});
    expect(expandRangeSelection({}, sample.length), <int>{});
  });

  test('copySelectedLines giữ đúng thứ tự gốc dù chọn lộn xộn', () {
    expect(copySelectedLines(sample, {3, 1}), ['Câu 2', 'Câu 4']);
  });

  test('pasteLinesAt chèn đúng đầu, giữa và cuối danh sách', () {
    expect(pasteLinesAt(sample, ['A', 'B'], 0),
        ['A', 'B', 'Câu 1', 'Câu 2', 'Câu 3', 'Câu 4', 'Câu 5']);
    expect(pasteLinesAt(sample, ['A'], 2),
        ['Câu 1', 'Câu 2', 'A', 'Câu 3', 'Câu 4', 'Câu 5']);
    expect(pasteLinesAt(sample, ['Z'], 99),
        ['Câu 1', 'Câu 2', 'Câu 3', 'Câu 4', 'Câu 5', 'Z']);
  });

  test('duplicateSelectedLines nhân đôi ngay dưới câu cuối được chọn', () {
    expect(duplicateSelectedLines(sample, {1, 2}),
        ['Câu 1', 'Câu 2', 'Câu 3', 'Câu 2', 'Câu 3', 'Câu 4', 'Câu 5']);
  });

  test('deleteSelectedLines xoá đúng các câu đã chọn', () {
    expect(deleteSelectedLines(sample, {0, 2, 4}), ['Câu 2', 'Câu 4']);
  });

  test('editLineAt sửa 1 câu hoặc tách thành nhiều câu bằng Enter', () {
    expect(editLineAt(sample, 1, 'Câu 2a\nCâu 2b'),
        ['Câu 1', 'Câu 2a', 'Câu 2b', 'Câu 3', 'Câu 4', 'Câu 5']);
  });

  test('reorderLine kéo lên và kéo xuống đúng quy ước ReorderableListView', () {
    expect(reorderLine(sample, 0, 3), ['Câu 2', 'Câu 3', 'Câu 1', 'Câu 4', 'Câu 5']);
    expect(reorderLine(sample, 4, 1), ['Câu 1', 'Câu 5', 'Câu 2', 'Câu 3', 'Câu 4']);
  });
}
