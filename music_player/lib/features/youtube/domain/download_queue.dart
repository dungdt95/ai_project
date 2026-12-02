/// Hàng đợi tải tuần tự theo videoId (thuần, có unit test).
class DownloadQueue {
  final _ids = <String>[];

  bool get isEmpty => _ids.isEmpty;
  int get length => _ids.length;
  bool contains(String id) => _ids.contains(id);

  /// Thêm các [ids] chưa có trong hàng đợi và không thuộc [skip] (đã có trong
  /// thư viện / đang tải). Trả về các id thật sự được thêm, giữ thứ tự.
  List<String> enqueue(Iterable<String> ids, {Set<String> skip = const {}}) {
    final added = <String>[];
    for (final id in ids) {
      if (skip.contains(id) || _ids.contains(id)) continue;
      _ids.add(id);
      added.add(id);
    }
    return added;
  }

  /// Lấy bài kế tiếp chưa có theo [alreadyHave]; các bài đã có bị bỏ qua và trả
  /// về trong `skipped` để người gọi dọn trạng thái.
  ({String? next, List<String> skipped}) takeNext(
      bool Function(String id) alreadyHave) {
    final skipped = <String>[];
    while (_ids.isNotEmpty) {
      final id = _ids.removeAt(0);
      if (alreadyHave(id)) {
        skipped.add(id);
      } else {
        return (next: id, skipped: skipped);
      }
    }
    return (next: null, skipped: skipped);
  }

  bool remove(String id) => _ids.remove(id);

  void clear() => _ids.clear();
}
