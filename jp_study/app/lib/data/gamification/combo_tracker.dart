import '../srs/srs_scheduler.dart';

/// Chuỗi trả lời tốt liên tiếp trong một phiên (M6.3). Chỉ để hiển thị: KHÔNG lưu DB, KHÔNG đổi lịch FSRS (§8.1).
class ComboTracker {
  ComboTracker({this.milestoneEvery = 5});

  final int milestoneEvery;
  int _current = 0;
  int _max = 0;

  int get current => _current;
  int get max => _max;

  /// Ghi một kết quả. Trả số combo nếu vừa chạm mốc (5, 10, 15, …), ngược lại `null`.
  int? record({required bool positive}) {
    if (!positive) {
      _current = 0;
      return null;
    }
    _current++;
    if (_current > _max) _max = _current;
    return _current % milestoneEvery == 0 ? _current : null;
  }

  /// Đánh giá thẻ: từ Khó trở lên là tốt, Quên reset. Không có thưởng riêng cho "Dễ".
  int? recordRating(int rating) => record(positive: rating >= SrsRating.hard);
}
