import 'package:path/path.dart' as p;
import 'song.dart';

/// Chuẩn hoá đường dẫn để so sánh trùng (bỏ `..`, `.`, dấu `/` thừa).
String normalizeSongPath(String path) => p.normalize(path);

/// Bài trong [songs] mà file không còn nằm trong [existingPaths]
/// (tập đường dẫn đã chuẩn hoá của các file còn tồn tại).
List<Song> selectMissingSongs(List<Song> songs, Set<String> existingPaths) =>
    songs.where((s) => !existingPaths.contains(normalizeSongPath(s.filePath))).toList();

/// Bản ghi MediaStore đã có trong thư viện nếu trùng `id` hoặc trùng đường dẫn
/// (bài đã được chuyển ra thư mục Music giữ id cũ nhưng đường dẫn mới).
bool isAlreadyInLibrary({
  required String id,
  required String path,
  required Set<String> knownIds,
  required Set<String> knownPaths,
}) =>
    knownIds.contains(id) || knownPaths.contains(normalizeSongPath(path));
