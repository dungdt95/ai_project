/// Tiến độ của một chủ đề (lưu theo topicId, giữ lại cả khi gỡ gói).
class TopicProgress {
  const TopicProgress({
    this.videoWatched = false,
    this.bestStars = 0,
    this.unlockedStickers = const [],
  });

  static const empty = TopicProgress();

  final bool videoWatched;

  /// 0–3.
  final int bestStars;
  final List<String> unlockedStickers;

  TopicProgress copyWith({
    bool? videoWatched,
    int? bestStars,
    List<String>? unlockedStickers,
  }) => TopicProgress(
    videoWatched: videoWatched ?? this.videoWatched,
    bestStars: bestStars ?? this.bestStars,
    unlockedStickers: unlockedStickers ?? this.unlockedStickers,
  );

  Map<String, Object> toMap() => {
    'videoWatched': videoWatched,
    'bestStars': bestStars,
    'unlockedStickers': List<String>.of(unlockedStickers),
  };

  /// Đọc an toàn: dữ liệu hỏng/thiếu → giá trị mặc định.
  factory TopicProgress.fromMap(Map<dynamic, dynamic>? map) {
    if (map == null) return empty;
    final watched = map['videoWatched'];
    final stars = map['bestStars'];
    final stickers = map['unlockedStickers'];
    return TopicProgress(
      videoWatched: watched is bool ? watched : false,
      bestStars: stars is int ? stars.clamp(0, 3) : 0,
      unlockedStickers: stickers is List
          ? List.unmodifiable(stickers.whereType<String>())
          : const [],
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TopicProgress &&
      other.videoWatched == videoWatched &&
      other.bestStars == bestStars &&
      _listEq(other.unlockedStickers, unlockedStickers);

  @override
  int get hashCode =>
      Object.hash(videoWatched, bestStars, Object.hashAll(unlockedStickers));

  @override
  String toString() =>
      'TopicProgress(watched: $videoWatched, stars: $bestStars, stickers: $unlockedStickers)';
}

bool _listEq(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
