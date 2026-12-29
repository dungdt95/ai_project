import 'package:path/path.dart' as p;
import 'song.dart';

/// Các phần mở rộng file âm thanh hỗ trợ khi quét thư mục trên Desktop.
const kSupportedAudioExtensions = <String>{
  '.mp3',
  '.m4a',
  '.wav',
  '.flac',
  '.ogg',
  '.aac',
  '.opus',
  '.wma',
};

/// `true` nếu đường dẫn có phần mở rộng thuộc [kSupportedAudioExtensions].
bool isSupportedAudioFile(String path) =>
    kSupportedAudioExtensions.contains(p.extension(path).toLowerCase());

/// Tách `Nghệ sĩ - Tên bài hát` từ tên file (có thể kèm đường dẫn/phần mở rộng).
({String title, String artist}) parseSongTitleArtistFromFileName(
  String fileName,
) {
  var base = p.basename(fileName);
  if (kSupportedAudioExtensions.contains(p.extension(base).toLowerCase())) {
    base = p.basenameWithoutExtension(base);
  }
  base = base.trim();
  if (base.isEmpty) return (title: 'Unknown', artist: 'Unknown');

  if (base.contains(' - ')) {
    final parts = base.split(' - ');
    final artist = parts[0].trim();
    final title = parts.sublist(1).join(' - ').trim();
    return (
      title: title.isEmpty ? base : title,
      artist: artist.isEmpty ? 'Unknown' : artist,
    );
  }
  return (title: base, artist: 'Unknown');
}

/// Chuẩn hoá đường dẫn để so sánh trùng (bỏ `..`, `.`, dấu `/` thừa).
String normalizeSongPath(String path) => p.normalize(path);

/// Bài trong [songs] mà file không còn nằm trong [existingPaths]
/// (tập đường dẫn đã chuẩn hoá của các file còn tồn tại).
List<Song> selectMissingSongs(List<Song> songs, Set<String> existingPaths) =>
    songs
        .where((s) => !existingPaths.contains(normalizeSongPath(s.filePath)))
        .toList();

/// Bản ghi MediaStore đã có trong thư viện nếu trùng `id` hoặc trùng đường dẫn
/// (bài đã được chuyển ra thư mục Music giữ id cũ nhưng đường dẫn mới).
bool isAlreadyInLibrary({
  required String id,
  required String path,
  required Set<String> knownIds,
  required Set<String> knownPaths,
}) =>
    knownIds.contains(id) || knownPaths.contains(normalizeSongPath(path));
