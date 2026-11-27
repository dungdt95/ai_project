import 'package:jpack_core/jpack_core.dart';

import 'grammar_drill_ref.dart';

/// Controller thuần (không Flutter) cho 3 kiểu mini-drill; việc chấm luôn qua [scoreDrill] (jpack_core).

/// `build`: chạm mảnh (đã trộn tất định theo uid drill) để xếp vào câu; chạm mảnh đã xếp hoặc "Xoá" để gỡ.
class BuildDrillController {
  BuildDrillController(this.drill, String seedKey) : displayOrder = buildDisplayOrder(drill, seedKey);

  final BuildDrill drill;

  /// Thứ tự HIỂN THỊ các mảnh: hoán vị các chỉ số của `drill.chunks`.
  final List<int> displayOrder;
  final List<int> _placed = [];
  bool? _result;

  /// Các mảnh đã xếp (chỉ số trong `chunks`), theo thứ tự đặt.
  List<int> get placed => List.unmodifiable(_placed);
  bool? get result => _result;
  bool get checked => _result != null;
  bool get isFull => _placed.length == drill.chunks.length;
  bool isPlaced(int chunk) => _placed.contains(chunk);

  /// Đặt mảnh [chunk] vào vị trí tiếp theo. `false` nếu đã chấm / đã đặt / ngoài phạm vi.
  bool place(int chunk) {
    if (checked || chunk < 0 || chunk >= drill.chunks.length || isPlaced(chunk)) return false;
    _placed.add(chunk);
    return true;
  }

  /// Gỡ mảnh ở vị trí [position]. `false` nếu đã chấm hoặc vị trí không có mảnh.
  bool removeAt(int position) {
    if (checked || position < 0 || position >= _placed.length) return false;
    _placed.removeAt(position);
    return true;
  }

  void clear() {
    if (!checked) _placed.clear();
  }

  /// Chấm khi đã xếp đủ; ngược lại `null`.
  bool? check() {
    if (checked) return _result;
    if (!isFull) return null;
    return _result = scoreDrill(drill, BuildAnswer([for (final i in _placed) drill.chunks[i]]));
  }

  /// Câu đúng (đã bỏ ruby) để hiện sau khi chấm.
  String get fullSentence => drill.chunks.map((c) => tryParseRuby(c) == null ? c : stripRuby(c)).join();
}

/// `cloze`: chọn một lựa chọn → chấm ngay, khoá lại.
class ClozeDrillController {
  ClozeDrillController(this.drill);

  final ClozeDrill drill;
  int? _selected;

  int? get selected => _selected;
  bool get answered => _selected != null;
  bool get isCorrect => _selected != null && scoreDrill(drill, ClozeAnswer(_selected!));

  bool select(int index) {
    if (answered || index < 0 || index >= drill.options.length) return false;
    _selected = index;
    return true;
  }
}

/// `spot_error`: bước 1 chạm mảnh cho là sai, bước 2 chọn cách sửa trong [options]; chấm sau bước 2.
class SpotErrorController {
  SpotErrorController(GrammarDrillRef ref)
    : drill = ref.drill as SpotErrorDrill,
      options = spotErrorOptions(ref.drill as SpotErrorDrill, ref.extras, ref.uid);

  final SpotErrorDrill drill;

  /// Các cách sửa (gồm đáp án đúng), đã trộn tất định theo uid drill.
  final List<String> options;
  int? _chunk;
  int? _fix;
  bool? _result;

  int? get chunk => _chunk;
  int? get fix => _fix;
  bool? get result => _result;
  bool get checked => _result != null;

  /// Chọn mảnh nghi sai (đổi được cho tới khi đã chọn cách sửa). `false` nếu đã chấm / ngoài phạm vi.
  bool pickChunk(int index) {
    if (checked || index < 0 || index >= drill.sentenceChunks.length) return false;
    _chunk = index;
    return true;
  }

  /// Chọn cách sửa → chấm. `false` nếu chưa chọn mảnh / đã chấm / ngoài phạm vi.
  bool pickFix(int index) {
    if (checked || _chunk == null || index < 0 || index >= options.length) return false;
    _fix = index;
    _result = scoreDrill(drill, SpotErrorAnswer(_chunk!, options[index]));
    return true;
  }

  /// Câu đã sửa đúng (đã bỏ ruby).
  String get correctedSentence => [
    for (var i = 0; i < drill.sentenceChunks.length; i++)
      i == drill.errorIndex ? drill.correction : drill.sentenceChunks[i],
  ].map((c) => tryParseRuby(c) == null ? c : stripRuby(c)).join();
}
