/// Quyết định khi nào một lần phát được tính là "1 lượt nghe" (thuần Dart, không phụ thuộc plugin).
///
/// Quy tắc: bài đã được NGHE (cộng dồn thời gian phát liên tục) ≥ 30s hoặc ≥ 50% độ dài,
/// lấy mốc nhỏ hơn; tối đa 1 lần mỗi lần bài trở thành bài hiện tại.
///
/// Cộng dồn các bước vị trí nhỏ thay vì so vị trí tuyệt đối: tua tới giữa bài không
/// được tính là đã nghe. Phát lại (repeat-one / repeat-all một bài) không đổi chỉ số
/// bài nên được nhận biết qua việc vị trí nhảy ngược về gần đầu sau khi đã đếm.
class PlayCountTracker {
  PlayCountTracker({
    required this.onCounted,
    this.minListen = const Duration(seconds: 30),
    this.maxTick = const Duration(seconds: 5),
  });

  final void Function(String songId) onCounted;
  final Duration minListen;

  /// Bước vị trí lớn hơn mức này coi là tua/nhảy, không cộng vào thời gian đã nghe.
  final Duration maxTick;

  String? _songId;
  Duration _duration = Duration.zero;
  Duration _listened = Duration.zero;
  Duration? _lastPos;
  bool _counted = false;

  /// Bài hiện tại đổi. Gọi lại với cùng [songId] thì không đặt lại. [id] null: không còn bài.
  void onSongChanged(String? id, {Duration duration = Duration.zero}) {
    if (id != null && id == _songId) return;
    _songId = id;
    _duration = duration;
    _listened = Duration.zero;
    _lastPos = null;
    _counted = false;
  }

  void onDuration(Duration duration) {
    if (duration > Duration.zero) _duration = duration;
  }

  void onPosition(Duration pos) {
    final id = _songId;
    if (id == null) return;
    final last = _lastPos;
    _lastPos = pos;
    if (last == null) return;

    final delta = pos - last;
    if (delta < Duration.zero) {
      // Nhảy ngược về đầu sau khi đã đếm = phát lại từ đầu: cho phép đếm lượt mới.
      if (_counted && pos < const Duration(seconds: 3) && -delta > const Duration(seconds: 3)) {
        _counted = false;
        _listened = Duration.zero;
      }
      return;
    }
    if (_counted || delta > maxTick) return;

    _listened += delta;
    if (_listened >= _threshold) {
      _counted = true;
      onCounted(id);
    }
  }

  Duration get _threshold {
    if (_duration <= Duration.zero) return minListen;
    final half = _duration ~/ 2;
    return half < minListen ? half : minListen;
  }
}
