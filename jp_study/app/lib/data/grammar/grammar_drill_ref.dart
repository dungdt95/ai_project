import 'package:jpack_core/jpack_core.dart';

/// Một mini-drill cụ thể của một mẫu ngữ pháp: định danh bằng `drill:<grammar_uid>:<index>` (kế hoạch §2.4).
/// Không phải mục của gói nên không có thẻ SRS riêng; `linked_uids` luôn là `[grammar_uid]`.
class GrammarDrillRef {
  const GrammarDrillRef({required this.grammarUid, required this.index, required this.extras});

  final String grammarUid;
  final int index;

  /// Toàn bộ extras của mẫu (cần để chọn đáp án nhiễu cho `spot_error`).
  final GrammarExtras extras;

  MiniDrill get drill => extras.miniDrills[index];
  String get uid => drillUid(grammarUid, index);
  List<String> get linkedUids => [grammarUid];

  /// Dựng lại từ uid; `null` nếu chỉ số không còn (gói cập nhật làm đổi/bớt drill) hoặc không có extras.
  static GrammarDrillRef? tryCreate(String grammarUid, int index, GrammarExtras? extras) {
    if (extras == null || index < 0 || index >= extras.miniDrills.length) return null;
    return GrammarDrillRef(grammarUid: grammarUid, index: index, extras: extras);
  }

  /// Toàn bộ drill của mẫu theo thứ tự trong gói.
  static List<GrammarDrillRef> allOf(String grammarUid, GrammarExtras? extras) => [
    for (var i = 0; i < (extras?.miniDrills.length ?? 0); i++)
      GrammarDrillRef(grammarUid: grammarUid, index: i, extras: extras!),
  ];
}
