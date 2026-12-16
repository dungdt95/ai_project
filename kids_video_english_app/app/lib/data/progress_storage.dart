import 'package:hive_ce/hive.dart';

import '../domain/models/topic_progress.dart';

abstract class ProgressStorage {
  Future<TopicProgress> get(String topicId);

  Future<void> markVideoWatched(String topicId);

  /// Ghi kết quả một phiên chơi: giữ bestStars lớn nhất và mở khóa sticker kế tiếp
  /// (theo thứ tự [stickers]) chưa có. Trả sticker mới mở khóa, hoặc null nếu đã đủ.
  Future<String?> recordSession(
    String topicId,
    int stars,
    List<String> stickers,
  );

  Future<Map<String, TopicProgress>> all();
}

/// Logic dùng chung cho mọi cài đặt lưu trữ.
TopicProgress applySession(
  TopicProgress old,
  int stars,
  List<String> stickers, {
  required void Function(String? unlocked) onUnlocked,
}) {
  String? next;
  for (final s in stickers) {
    if (!old.unlockedStickers.contains(s)) {
      next = s;
      break;
    }
  }
  onUnlocked(next);
  final best = stars.clamp(0, 3);
  return old.copyWith(
    bestStars: best > old.bestStars ? best : old.bestStars,
    unlockedStickers: next == null
        ? old.unlockedStickers
        : [...old.unlockedStickers, next],
  );
}

class HiveProgressStorage implements ProgressStorage {
  HiveProgressStorage(this._box);

  final Box<Map> _box;

  @override
  Future<TopicProgress> get(String topicId) async =>
      TopicProgress.fromMap(_box.get(topicId));

  @override
  Future<void> markVideoWatched(String topicId) async {
    final cur = TopicProgress.fromMap(_box.get(topicId));
    if (cur.videoWatched) return;
    await _box.put(topicId, cur.copyWith(videoWatched: true).toMap());
  }

  @override
  Future<String?> recordSession(
    String topicId,
    int stars,
    List<String> stickers,
  ) async {
    String? unlocked;
    final updated = applySession(
      TopicProgress.fromMap(_box.get(topicId)),
      stars,
      stickers,
      onUnlocked: (s) => unlocked = s,
    );
    await _box.put(topicId, updated.toMap());
    return unlocked;
  }

  @override
  Future<Map<String, TopicProgress>> all() async => {
    for (final k in _box.keys)
      if (k is String) k: TopicProgress.fromMap(_box.get(k)),
  };
}

class InMemoryProgressStorage implements ProgressStorage {
  final Map<String, TopicProgress> _data = {};

  @override
  Future<TopicProgress> get(String topicId) async =>
      _data[topicId] ?? TopicProgress.empty;

  @override
  Future<void> markVideoWatched(String topicId) async {
    _data[topicId] = (_data[topicId] ?? TopicProgress.empty).copyWith(
      videoWatched: true,
    );
  }

  @override
  Future<String?> recordSession(
    String topicId,
    int stars,
    List<String> stickers,
  ) async {
    String? unlocked;
    _data[topicId] = applySession(
      _data[topicId] ?? TopicProgress.empty,
      stars,
      stickers,
      onUnlocked: (s) => unlocked = s,
    );
    return unlocked;
  }

  @override
  Future<Map<String, TopicProgress>> all() async => Map.of(_data);
}
