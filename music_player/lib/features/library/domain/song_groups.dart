import '../../../core/util/vi_normalize.dart';
import 'song.dart';

const unknownArtist = 'Unknown';
const unknownAlbum = 'Unknown Album';

/// Một nhóm bài (nghệ sĩ hoặc album).
class SongGroup {
  const SongGroup({required this.name, required this.songs, this.artworkPath});

  /// Tên hiển thị: biến thể viết phổ biến nhất trong nhóm.
  final String name;
  final List<Song> songs;

  /// Ảnh bìa của bài đầu tiên có ảnh, null nếu không bài nào có.
  final String? artworkPath;
}

List<SongGroup> groupByArtist(List<Song> songs) =>
    _group(songs, (s) => s.artist, unknownArtist);

List<SongGroup> groupByAlbum(List<Song> songs) =>
    _group(songs, (s) => s.album, unknownAlbum);

/// Gom theo tên đã [foldVietnamese] (bỏ qua hoa/thường + dấu). Nhóm sắp theo tên
/// đã fold; nhóm "Unknown" (hoặc tên rỗng) xếp cuối. Thứ tự bài trong nhóm giữ như [songs].
List<SongGroup> _group(
    List<Song> songs, String Function(Song) keyOf, String unknownName) {
  final unknownKey = foldVietnamese(unknownName);
  final byKey = <String, List<Song>>{};
  for (final s in songs) {
    var key = foldVietnamese(keyOf(s));
    if (key.isEmpty) key = unknownKey;
    byKey.putIfAbsent(key, () => []).add(s);
  }

  final groups = <String, SongGroup>{};
  byKey.forEach((key, list) {
    final isUnknown = key == unknownKey;
    groups[key] = SongGroup(
      name: isUnknown ? unknownName : _mostCommonName(list.map(keyOf)),
      songs: list,
      artworkPath: list.map((s) => s.artworkPath).whereType<String>().firstOrNull,
    );
  });

  final keys = groups.keys.toList()
    ..sort((a, b) {
      if (a == unknownKey) return b == unknownKey ? 0 : 1;
      if (b == unknownKey) return -1;
      return a.compareTo(b);
    });
  return [for (final k in keys) groups[k]!];
}

/// Biến thể xuất hiện nhiều nhất; hoà thì lấy biến thể xuất hiện trước.
String _mostCommonName(Iterable<String> names) {
  final counts = <String, int>{};
  for (final n in names) {
    final t = n.trim();
    if (t.isEmpty) continue;
    counts[t] = (counts[t] ?? 0) + 1;
  }
  if (counts.isEmpty) return '';
  var best = counts.entries.first;
  for (final e in counts.entries) {
    if (e.value > best.value) best = e;
  }
  return best.key;
}

/// Chuỗi đã fold để tìm kiếm của một bài (title + artist + album).
String songSearchKey(Song s) =>
    foldVietnamese('${s.title} ${s.artist} ${s.album}');

/// Lọc [songs] theo [query] (đã/chưa fold đều được). [keyCache] là cache id → chuỗi
/// đã fold, do người gọi giữ để không fold lại mỗi lần gõ phím.
List<Song> filterSongs(List<Song> songs, String query, Map<String, String> keyCache) {
  final q = foldVietnamese(query);
  if (q.isEmpty) return songs;
  return songs
      .where((s) => (keyCache[s.id] ??= songSearchKey(s)).contains(q))
      .toList();
}

/// Lọc nhóm theo tên nhóm (đã fold).
List<SongGroup> filterGroups(List<SongGroup> groups, String query) {
  final q = foldVietnamese(query);
  if (q.isEmpty) return groups;
  return groups.where((g) => foldVietnamese(g.name).contains(q)).toList();
}
