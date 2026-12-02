import '../../features/library/domain/song.dart';

/// Trạng thái phát được lưu để khôi phục khi mở lại app. Thuần Dart, không phụ thuộc plugin.
class PlaybackSnapshot {
  const PlaybackSnapshot({
    required this.queueIds,
    required this.index,
    required this.positionMs,
    required this.shuffle,
    required this.repeat,
  });

  final List<String> queueIds;

  /// Chỉ số trong [queueIds] (thứ tự gốc, không phải thứ tự shuffle).
  final int index;
  final int positionMs;
  final bool shuffle;

  /// Tên của `AudioServiceRepeatMode` (none/one/all/group).
  final String repeat;

  Map<String, dynamic> toMap() => {
        'queueIds': queueIds,
        'index': index,
        'positionMs': positionMs,
        'shuffle': shuffle,
        'repeat': repeat,
      };

  /// Trả null nếu dữ liệu hỏng/thiếu/index ngoài biên để không làm app lỗi khi khởi động.
  static PlaybackSnapshot? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final ids = raw['queueIds'];
    final index = raw['index'];
    if (ids is! List || ids.isEmpty || !ids.every((e) => e is String)) return null;
    if (index is! int || index < 0 || index >= ids.length) return null;
    final pos = raw['positionMs'];
    final shuffle = raw['shuffle'];
    final repeat = raw['repeat'];
    return PlaybackSnapshot(
      queueIds: ids.cast<String>().toList(),
      index: index,
      positionMs: pos is int && pos > 0 ? pos : 0,
      shuffle: shuffle is bool ? shuffle : false,
      repeat: repeat is String ? repeat : 'none',
    );
  }
}

/// Kết quả lọc hàng đợi theo file còn tồn tại.
class PlayableQueue {
  const PlayableQueue({
    required this.songs,
    required this.index,
    required this.skipped,
    required this.selectedMissing,
  });

  final List<Song> songs;

  /// Chỉ số của bài được chọn trong [songs] đã lọc (0 nếu [selectedMissing]).
  final int index;

  /// Số bài bị bỏ qua vì file không còn (không tính bài được chọn nếu nó mất).
  final int skipped;
  final bool selectedMissing;
}

/// Lọc bỏ bài mất file và tính lại chỉ số của bài [index]. [exists] truyền vào để test được.
Future<PlayableQueue> filterPlayable(
  List<Song> queue,
  int index,
  Future<bool> Function(String path) exists,
) async {
  final flags = await Future.wait(queue.map((s) => exists(s.filePath)));
  if (index < 0 || index >= queue.length || !flags[index]) {
    return const PlayableQueue(songs: [], index: 0, skipped: 0, selectedMissing: true);
  }
  final songs = <Song>[];
  var newIndex = 0;
  for (var i = 0; i < queue.length; i++) {
    if (!flags[i]) continue;
    if (i == index) newIndex = songs.length;
    songs.add(queue[i]);
  }
  return PlayableQueue(
    songs: songs,
    index: newIndex,
    skipped: queue.length - songs.length,
    selectedMissing: false,
  );
}
