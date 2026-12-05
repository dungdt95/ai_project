import 'song.dart';

/// Số bài tối đa của "Nghe gần đây" và "Nghe nhiều nhất".
const autoPlaylistLimit = 50;

/// Các playlist tự động: tính động từ thư viện, không lưu Hive, chỉ đọc.
enum AutoPlaylistKind {
  favorites('Yêu thích'),
  recent('Nghe gần đây'),
  mostPlayed('Nghe nhiều nhất');

  const AutoPlaylistKind(this.title);
  final String title;
}

/// Bài của một playlist tự động theo [kind]. Không sửa [songs].
List<Song> selectAutoPlaylist(AutoPlaylistKind kind, List<Song> songs,
    {int limit = autoPlaylistLimit}) {
  switch (kind) {
    case AutoPlaylistKind.favorites:
      return songs.where((s) => s.isFavorite).toList();
    case AutoPlaylistKind.recent:
      final list = songs.where((s) => s.lastPlayedAt != null).toList()
        ..sort((a, b) => b.lastPlayedAt!.compareTo(a.lastPlayedAt!));
      return list.take(limit).toList();
    case AutoPlaylistKind.mostPlayed:
      final list = songs.where((s) => s.playCount > 0).toList()
        ..sort((a, b) {
          final c = b.playCount.compareTo(a.playCount);
          if (c != 0) return c;
          // Bằng lượt nghe: bài nghe gần đây hơn lên trước.
          final at = a.lastPlayedAt, bt = b.lastPlayedAt;
          if (at == null || bt == null) return at == null ? (bt == null ? 0 : 1) : -1;
          return bt.compareTo(at);
        });
      return list.take(limit).toList();
  }
}
