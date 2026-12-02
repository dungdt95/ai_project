import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import '../../../core/database/hive_boxes.dart';
import '../../../core/storage/app_dirs.dart';
import '../domain/file_id.dart';
import '../domain/song.dart';

class LocalMusicRepo {
  final _query = OnAudioQuery();

  // ── Permissions ───────────────────────────────────────────────────────────

  Future<bool> requestPermission() async {
    return await _query.permissionsRequest();
  }

  // ── Scan via Android MediaStore (real ID3 metadata) ───────────────────────

  Future<List<Song>> scanStorage() async {
    final granted = await requestPermission();
    if (!granted) return [];

    final existing = HiveBoxes.songs.values.map((s) => s.id).toSet();
    final added = <Song>[];

    final songModels = await _query.querySongs(
      sortType: SongSortType.TITLE,
      orderType: OrderType.ASC_OR_SMALLER,
      uriType: UriType.EXTERNAL,
      ignoreCase: true,
    );

    for (final model in songModels) {
      if (existing.contains(model.id.toString())) continue;
      // Skip very short clips (< 30s) — ringtones, notif sounds etc.
      if ((model.duration ?? 0) < 30000) continue;
      if (!File(model.data).existsSync()) continue;

      final artPath = await _saveArtwork(model.id);
      final song = Song(
        id: model.id.toString(),
        title: model.title,
        artist: model.artist ?? 'Unknown',
        album: model.album ?? 'Unknown Album',
        filePath: model.data,
        durationMs: model.duration ?? 0,
        artworkPath: artPath,
        addedAt: DateTime.now(),
      );
      await HiveBoxes.songs.put(song.id, song);
      added.add(song);
    }
    return added;
  }

  // ── Pick individual files ─────────────────────────────────────────────────

  Future<List<Song>> pickFiles() async {
    // pickFiles cho chọn nhiều file theo mặc định (tham số allowMultiple đã
    // deprecated, v12 chưa có API thay thế cho chọn nhiều).
    final files = await FilePicker.pickFiles(type: FileType.audio);

    final added = <Song>[];
    for (final f in files) {
      final original = f.path;
      if (original == null) continue;
      final path = await _persistIfCached(original);

      // Id cũ (không tiền tố) vẫn được xét để không nhập lại file đã có từ trước.
      if (manualFileExists(path, HiveBoxes.songs.containsKey)) continue;
      final id = manualFileId(path);

      final name = p.basenameWithoutExtension(path);
      String title = name, artist = 'Unknown';
      if (name.contains(' - ')) {
        final parts = name.split(' - ');
        artist = parts[0].trim();
        title = parts.sublist(1).join(' - ').trim();
      }

      final song = Song(
        id: id,
        title: title,
        artist: artist,
        album: 'Unknown Album',
        filePath: path,
        durationMs: 0,
        addedAt: DateTime.now(),
      );
      await HiveBoxes.songs.put(song.id, song);
      added.add(song);
    }
    return added;
  }

  /// file_picker (Android) copy file vào cache; cache có thể bị hệ thống dọn nên
  /// sao chép sang thư mục imported/ của app. Lỗi thì giữ đường dẫn gốc.
  Future<String> _persistIfCached(String path) async {
    try {
      final caches = [
        (await getTemporaryDirectory()).path,
        (await getApplicationCacheDirectory()).path,
      ];
      if (!caches.any((c) => p.isWithin(p.normalize(c), p.normalize(path)))) {
        return path;
      }
      final dir = await AppDirs.importedDir();
      final source = File(path);
      // Chọn lại đúng file đã nhập trước đó (cùng tên, cùng dung lượng): dùng lại
      // bản cũ để id (băm từ đường dẫn) trùng → pickFiles bỏ qua, không nhân bản.
      final existing = File(p.join(dir.path, p.basename(path)));
      final String target;
      if (existing.existsSync() &&
          await existing.length() == await source.length()) {
        target = existing.path;
      } else {
        target = _uniquePath(dir.path, p.basename(path));
        await source.copy(target);
      }
      try {
        await source.delete();
      } catch (e) {
        debugPrint('Không xoá được bản cache $path: $e');
      }
      return target;
    } catch (e) {
      debugPrint('Không sao chép được file đã chọn: $e');
      return path;
    }
  }

  static String _uniquePath(String dir, String name) {
    final base = p.basenameWithoutExtension(name);
    final ext = p.extension(name);
    var candidate = p.join(dir, name);
    for (var i = 1; File(candidate).existsSync(); i++) {
      candidate = p.join(dir, '$base ($i)$ext');
    }
    return candidate;
  }

  // ── Artwork ───────────────────────────────────────────────────────────────

  Future<String?> _saveArtwork(int songId) async {
    try {
      final bytes = await _query.queryArtwork(
        songId,
        ArtworkType.AUDIO,
        quality: 85,
        size: 300,
      );
      if (bytes == null || bytes.isEmpty) return null;
      return await _writeArtwork(songId.toString(), bytes);
    } catch (e) {
      debugPrint('Artwork error for $songId: $e');
      return null;
    }
  }

  static Future<String?> _writeArtwork(String id, Uint8List bytes) async {
    try {
      final dir = await AppDirs.artworkDir();
      final file = File(p.join(dir.path, '$id.jpg'));
      await file.writeAsBytes(bytes);
      return file.path;
    } catch (e) {
      debugPrint('Không lưu được ảnh bìa $id: $e');
      return null;
    }
  }

  // ── Read ──────────────────────────────────────────────────────────────────

  List<Song> getAllSongs() {
    return HiveBoxes.songs.values.toList();
  }

  /// Xoá bài khỏi Hive, xoá ảnh bìa do app tạo, và (nếu [deleteFile]) xoá file
  /// audio — chỉ khi file nằm trong thư mục MusicPlayer/ của app. File của
  /// MediaStore/người dùng không bao giờ bị xoá.
  Future<void> removeSong(Song song, {bool deleteFile = false}) async {
    await HiveBoxes.songs.delete(song.id);
    await HiveBoxes.lyrics.delete(song.id);
    try {
      final art = song.artworkPath;
      if (art != null) {
        final artDir = await AppDirs.artworkDir();
        if (isAppOwnedFile(art, artDir.path)) await _deleteIfExists(art);
      }
      if (deleteFile) {
        final musicDir = await AppDirs.musicDir();
        if (isAppOwnedFile(song.filePath, musicDir.path)) {
          await _deleteIfExists(song.filePath);
        }
      }
    } catch (e) {
      debugPrint('Lỗi dọn file của bài ${song.id}: $e');
    }
  }

  static Future<void> _deleteIfExists(String path) async {
    final f = File(path);
    if (await f.exists()) await f.delete();
  }
}
