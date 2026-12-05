/// Một bài đang chờ/đang tải, đủ thông tin để hiện lại và tải tiếp sau khi mở lại app.
class PendingDownload {
  const PendingDownload({
    required this.videoId,
    required this.title,
    required this.author,
    required this.thumbnailUrl,
    this.durationSeconds,
  });

  final String videoId;
  final String title;
  final String author;
  final String thumbnailUrl;
  final int? durationSeconds;

  Map<String, dynamic> toMap() => {
        'videoId': videoId,
        'title': title,
        'author': author,
        'thumbnailUrl': thumbnailUrl,
        'durationSeconds': durationSeconds,
      };

  /// null nếu [raw] không phải bản ghi hợp lệ (thiếu/sai kiểu `videoId`).
  static PendingDownload? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['videoId'];
    if (id is! String || id.isEmpty) return null;
    String str(Object? v) => v is String ? v : '';
    final d = raw['durationSeconds'];
    return PendingDownload(
      videoId: id,
      title: str(raw['title']),
      author: str(raw['author']),
      thumbnailUrl: str(raw['thumbnailUrl']),
      durationSeconds: d is int ? d : null,
    );
  }
}

List<Map<String, dynamic>> encodePendingDownloads(List<PendingDownload> items) =>
    [for (final i in items) i.toMap()];

/// Đọc danh sách đã lưu: bỏ phần tử hỏng và phần tử trùng `videoId`, giữ thứ tự.
/// Dữ liệu không phải danh sách → rỗng (không ném lỗi).
List<PendingDownload> decodePendingDownloads(Object? raw) {
  if (raw is! List) return const [];
  final seen = <String>{};
  final out = <PendingDownload>[];
  for (final item in raw) {
    final p = PendingDownload.fromMap(item);
    if (p != null && seen.add(p.videoId)) out.add(p);
  }
  return out;
}

/// Danh sách cần lưu: các bài [active] (đang chờ/tải) rồi tới các bài [unresolved]
/// (còn lại từ lần trước, người dùng chưa chọn "Tải tiếp"/"Bỏ") chưa có trong [active].
List<PendingDownload> mergePending(
    List<PendingDownload> active, List<PendingDownload> unresolved) {
  final ids = {for (final a in active) a.videoId};
  return [...active, ...unresolved.where((u) => !ids.contains(u.videoId))];
}
