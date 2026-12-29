import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../features/library/domain/file_id.dart';
import '../features/library/domain/scan_logic.dart';
import '../features/lyrics/domain/lyrics_data.dart';
import '../features/sync/domain/sync_models.dart';

/// Bản ghi bài hát lưu trong `pc_library.json` (Pure Dart, không phụ thuộc Flutter/Hive).
class PcSong {
  const PcSong({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.durationMs,
    required this.filePath,
    this.artworkPath,
    required this.addedAtMs,
    this.isFavorite = false,
    this.playCount = 0,
    this.lastPlayedAtMs,
  });

  final String id;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final String filePath;
  final String? artworkPath;
  final int addedAtMs;
  final bool isFavorite;
  final int playCount;
  final int? lastPlayedAtMs;

  PcSong copyWith({
    String? id,
    String? title,
    String? artist,
    String? album,
    int? durationMs,
    String? filePath,
    String? artworkPath,
    bool clearArtworkPath = false,
    int? addedAtMs,
    bool? isFavorite,
    int? playCount,
    int? lastPlayedAtMs,
  }) =>
      PcSong(
        id: id ?? this.id,
        title: title ?? this.title,
        artist: artist ?? this.artist,
        album: album ?? this.album,
        durationMs: durationMs ?? this.durationMs,
        filePath: filePath ?? this.filePath,
        artworkPath:
            clearArtworkPath ? null : (artworkPath ?? this.artworkPath),
        addedAtMs: addedAtMs ?? this.addedAtMs,
        isFavorite: isFavorite ?? this.isFavorite,
        playCount: playCount ?? this.playCount,
        lastPlayedAtMs: lastPlayedAtMs ?? this.lastPlayedAtMs,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'album': album,
        'durationMs': durationMs,
        'filePath': filePath,
        if (artworkPath != null) 'artworkPath': artworkPath,
        'addedAtMs': addedAtMs,
        'isFavorite': isFavorite,
        'playCount': playCount,
        if (lastPlayedAtMs != null) 'lastPlayedAtMs': lastPlayedAtMs,
      };

  Map<String, dynamic> toClientJson({required bool hasArtwork}) => {
        'id': id,
        'title': title,
        'artist': artist,
        'album': album,
        'durationMs': durationMs,
        'fileName': filePath.isNotEmpty ? p.basename(filePath) : '',
        'addedAtMs': addedAtMs,
        'isFavorite': isFavorite,
        'playCount': playCount,
        if (lastPlayedAtMs != null) 'lastPlayedAtMs': lastPlayedAtMs,
        'hasArtwork': hasArtwork,
      };

  static PcSong? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final title = raw['title'];
    if (id is! String || id.isEmpty || title is! String) return null;
    return PcSong(
      id: id,
      title: title,
      artist: raw['artist'] is String ? raw['artist'] as String : 'Unknown',
      album: raw['album'] is String ? raw['album'] as String : 'Unknown Album',
      durationMs: max(0, _asInt(raw['durationMs']) ?? 0),
      filePath: raw['filePath'] is String ? raw['filePath'] as String : '',
      artworkPath:
          raw['artworkPath'] is String ? raw['artworkPath'] as String : null,
      addedAtMs: _asInt(raw['addedAtMs']) ?? 0,
      isFavorite: raw['isFavorite'] == true,
      playCount: max(0, _asInt(raw['playCount']) ?? 0),
      lastPlayedAtMs: _asInt(raw['lastPlayedAtMs']),
    );
  }
}

/// Bản ghi playlist lưu trong `pc_library.json`.
class PcPlaylist {
  const PcPlaylist({
    required this.id,
    required this.name,
    required this.songIds,
    required this.createdAtMs,
  });

  final String id;
  final String name;
  final List<String> songIds;
  final int createdAtMs;

  PcPlaylist copyWith({
    String? id,
    String? name,
    List<String>? songIds,
    int? createdAtMs,
  }) =>
      PcPlaylist(
        id: id ?? this.id,
        name: name ?? this.name,
        songIds: songIds ?? this.songIds,
        createdAtMs: createdAtMs ?? this.createdAtMs,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'songIds': songIds,
        'createdAtMs': createdAtMs,
      };

  static PcPlaylist? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    if (id is! String || id.isEmpty || name is! String) return null;
    final ids = raw['songIds'] is List
        ? (raw['songIds'] as List).whereType<String>().toList()
        : <String>[];
    return PcPlaylist(
      id: id,
      name: name,
      songIds: ids,
      createdAtMs: _asInt(raw['createdAtMs']) ?? 0,
    );
  }
}

/// Kho dữ liệu JSON thuần Dart cho chế độ chạy PC Server (không dùng Flutter/Hive).
class PcLibraryStore {
  PcLibraryStore(
    this.baseDir, {
    Uuid? uuid,
    DateTime Function()? clock,
  })  : _uuid = uuid ?? const Uuid(),
        _clock = clock ?? DateTime.now;

  final Directory baseDir;
  final Uuid _uuid;
  final DateTime Function() _clock;

  final Map<String, PcSong> _songs = {};
  final Map<String, PcPlaylist> _playlists = {};
  final Map<String, LyricsEntry> _lyrics = {};

  // Chuỗi hoá các lần ghi file `pc_library.json` để tránh xung đột `.tmp`.
  Future<void> _saveQueue = Future<void>.value();

  File get libraryFile => File(p.join(baseDir.path, 'pc_library.json'));
  Directory get syncedDir => Directory(p.join(baseDir.path, 'synced'));
  Directory get artworksDir => Directory(p.join(baseDir.path, 'artworks'));

  List<PcSong> get songs => _songs.values.toList(growable: false);
  List<PcPlaylist> get playlists => _playlists.values.toList(growable: false);
  Map<String, LyricsEntry> get lyrics => Map.unmodifiable(_lyrics);

  PcSong? getSong(String songId) => _songs[songId];
  PcPlaylist? getPlaylist(String playlistId) => _playlists[playlistId];

  Future<void> ensureDirectories() async {
    if (!await baseDir.exists()) {
      await baseDir.create(recursive: true);
    }
    if (!await syncedDir.exists()) {
      await syncedDir.create(recursive: true);
    }
    if (!await artworksDir.exists()) {
      await artworksDir.create(recursive: true);
    }
  }

  /// Tải dữ liệu từ `pc_library.json` (tạo thư mục nếu chưa có).
  Future<void> load() async {
    await ensureDirectories();
    _songs.clear();
    _playlists.clear();
    _lyrics.clear();

    final file = libraryFile;
    if (!await file.exists()) return;

    final content = await file.readAsString();
    if (content.trim().isEmpty) return;

    final Object? decoded;
    try {
      decoded = jsonDecode(content);
    } catch (_) {
      return;
    }
    if (decoded is! Map) return;

    if (decoded['songs'] is List) {
      for (final raw in decoded['songs'] as List) {
        final song = PcSong.fromJson(raw);
        if (song != null) _songs[song.id] = song;
      }
    }

    if (decoded['playlists'] is List) {
      for (final raw in decoded['playlists'] as List) {
        final pl = PcPlaylist.fromJson(raw);
        if (pl != null) _playlists[pl.id] = pl;
      }
    }

    if (decoded['lyrics'] is Map) {
      for (final entry in (decoded['lyrics'] as Map).entries) {
        if (entry.key is! String) continue;
        final parsed = LyricsEntry.fromMap(entry.value);
        if (parsed != null) _lyrics[entry.key as String] = parsed;
      }
    }
  }

  /// Lưu toàn bộ thư viện xuống `pc_library.json` theo cơ chế atomic (`.tmp` + rename).
  Future<void> save() {
    final next = _saveQueue.then((_) => _writeAtomic());
    _saveQueue = next.catchError((Object _) {});
    return next;
  }

  Future<void> _writeAtomic() async {
    await ensureDirectories();
    final payload = jsonEncode({
      'version': 1,
      'songs': _songs.values.map((s) => s.toJson()).toList(),
      'playlists': _playlists.values.map((pl) => pl.toJson()).toList(),
      'lyrics': {
        for (final e in _lyrics.entries) e.key: e.value.toMap(),
      },
    });
    final tmpFile = File('${libraryFile.path}.tmp');
    await tmpFile.writeAsString(payload, flush: true);
    await tmpFile.rename(libraryFile.path);
  }

  /// Tạo `SyncManifest` chuẩn 100% tương thích với `LanSyncClient` trên Android.
  Future<SyncManifest> buildManifest(String deviceName) async {
    final syncSongs = <SyncSongItem>[];
    for (final s in _songs.values) {
      var hasAudio = false;
      var fileSize = 0;
      if (s.filePath.isNotEmpty) {
        try {
          final f = File(s.filePath);
          if (await f.exists()) {
            hasAudio = true;
            fileSize = await f.length();
          }
        } catch (_) {}
      }

      var hasArtwork = false;
      String? artFileName;
      final artPath = s.artworkPath;
      if (artPath != null && artPath.isNotEmpty) {
        try {
          if (await File(artPath).exists()) {
            hasArtwork = true;
            artFileName = p.basename(artPath);
          }
        } catch (_) {}
      }

      final baseName = s.filePath.isNotEmpty
          ? p.basename(s.filePath)
          : '${sanitizeSyncFileName(s.title)}.mp3';

      syncSongs.add(SyncSongItem(
        id: s.id,
        title: s.title,
        artist: s.artist,
        album: s.album,
        durationMs: s.durationMs,
        addedAtMs: s.addedAtMs,
        fileName: baseName,
        fileSize: fileSize,
        artworkFileName: artFileName,
        isFavorite: s.isFavorite,
        playCount: s.playCount,
        lastPlayedAtMs: s.lastPlayedAtMs,
        hasAudioFile: hasAudio,
        hasArtwork: hasArtwork,
      ));
    }

    final syncPlaylists = _playlists.values
        .map((pl) => SyncPlaylistItem(
              id: pl.id,
              name: pl.name,
              songIds: List<String>.from(pl.songIds),
              createdAtMs: pl.createdAtMs,
            ))
        .toList();

    return SyncManifest(
      deviceName: deviceName.trim().isEmpty ? 'Music Player PC' : deviceName,
      platform: 'windows',
      generatedAtMs: _clock().millisecondsSinceEpoch,
      songs: syncSongs,
      playlists: syncPlaylists,
      lyrics: Map<String, LyricsEntry>.from(_lyrics),
    );
  }

  /// Quét đệ quy thư mục [folderPath] để thêm các file nhạc hợp lệ vào thư viện.
  Future<int> scanDirectory(String folderPath) async {
    final trimmed = folderPath.trim();
    if (trimmed.isEmpty) return 0;

    final dir = Directory(trimmed);
    if (!await dir.exists()) return 0;

    final knownIds = _songs.keys.toSet();
    final knownPaths = _songs.values
        .where((s) => s.filePath.isNotEmpty)
        .map((s) => normalizeSongPath(s.filePath))
        .toSet();

    var addedCount = 0;
    final nowMs = _clock().millisecondsSinceEpoch;

    await for (final entity in dir
        .list(recursive: true, followLinks: false)
        .handleError((Object _) {})) {
      if (entity is! File) continue;
      if (!isSupportedAudioFile(entity.path)) continue;

      final normalizedPath = normalizeSongPath(entity.path);
      final id = manualFileId(normalizedPath);
      if (manualFileExists(normalizedPath, knownIds.contains) ||
          isAlreadyInLibrary(
            id: id,
            path: normalizedPath,
            knownIds: knownIds,
            knownPaths: knownPaths,
          )) {
        continue;
      }

      final parsed = parseSongTitleArtistFromFileName(normalizedPath);
      knownIds.add(id);
      knownPaths.add(normalizedPath);

      _songs[id] = PcSong(
        id: id,
        title: parsed.title,
        artist: parsed.artist,
        album: 'Unknown Album',
        durationMs: 0,
        filePath: normalizedPath,
        addedAtMs: nowMs,
      );
      addedCount++;
    }

    if (addedCount > 0) {
      await save();
    }
    return addedCount;
  }

  Future<void> addOrUpdateSong(PcSong song) async {
    _songs[song.id] = song;
    await save();
  }

  Future<PcSong?> toggleFavorite(String songId) async {
    final song = _songs[songId];
    if (song == null) return null;
    final updated = song.copyWith(isFavorite: !song.isFavorite);
    _songs[songId] = updated;
    await save();
    return updated;
  }

  Future<PcSong?> recordPlay(String songId) async {
    final song = _songs[songId];
    if (song == null) return null;
    final updated = song.copyWith(
      playCount: song.playCount + 1,
      lastPlayedAtMs: _clock().millisecondsSinceEpoch,
    );
    _songs[songId] = updated;
    await save();
    return updated;
  }

  /// Xoá bài hát khỏi thư viện. Nếu [deleteFile] = true, chỉ xoá file thực tế
  /// khi đường dẫn nằm bên trong [baseDir] (chống path traversal / bảo vệ nhạc gốc).
  Future<bool> removeSong(String songId, {bool deleteFile = false}) async {
    final removed = _songs.remove(songId);
    if (removed == null) return false;

    for (final entry in _playlists.entries.toList()) {
      if (entry.value.songIds.contains(songId)) {
        _playlists[entry.key] = entry.value.copyWith(
          songIds: entry.value.songIds.where((id) => id != songId).toList(),
        );
      }
    }
    _lyrics.remove(songId);

    await save();

    if (deleteFile) {
      await _deleteIfWithinBase(removed.filePath);
      final art = removed.artworkPath;
      if (art != null) {
        await _deleteIfWithinBase(art);
      }
    }
    return true;
  }

  Future<void> _deleteIfWithinBase(String path) async {
    if (path.trim().isEmpty) return;
    if (!isWithinDirectory(path, baseDir.path)) return;
    try {
      final f = File(path);
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
  }

  Future<PcPlaylist> createPlaylist(String name) async {
    final cleanName = name.trim().isEmpty ? 'Playlist mới' : name.trim();
    final playlist = PcPlaylist(
      id: _uuid.v4(),
      name: cleanName,
      songIds: const [],
      createdAtMs: _clock().millisecondsSinceEpoch,
    );
    _playlists[playlist.id] = playlist;
    await save();
    return playlist;
  }

  Future<bool> deletePlaylist(String id) async {
    final removed = _playlists.remove(id);
    if (removed == null) return false;
    await save();
    return true;
  }

  Future<bool> addSongToPlaylist(String playlistId, String songId) async {
    final pl = _playlists[playlistId];
    if (pl == null || !_songs.containsKey(songId)) return false;
    if (pl.songIds.contains(songId)) return true;
    _playlists[playlistId] = pl.copyWith(
      songIds: [...pl.songIds, songId],
    );
    await save();
    return true;
  }

  Future<bool> removeSongFromPlaylist(String playlistId, String songId) async {
    final pl = _playlists[playlistId];
    if (pl == null) return false;
    if (!pl.songIds.contains(songId)) return true;
    _playlists[playlistId] = pl.copyWith(
      songIds: pl.songIds.where((id) => id != songId).toList(),
    );
    await save();
    return true;
  }

  LyricsEntry? getLyrics(String songId) => _lyrics[songId];

  Future<void> saveLyrics(String songId, LyricsEntry entry) async {
    _lyrics[songId] = entry;
    await save();
  }

  Future<String?> getAudioFilePath(String songId) async {
    final song = _songs[songId];
    if (song == null || song.filePath.isEmpty) return null;
    try {
      return await File(song.filePath).exists() ? song.filePath : null;
    } catch (_) {
      return null;
    }
  }

  Future<String?> getArtworkFilePath(String songId) async {
    final song = _songs[songId];
    final art = song?.artworkPath;
    if (art == null || art.isEmpty) return null;
    try {
      return await File(art).exists() ? art : null;
    } catch (_) {
      return null;
    }
  }

  /// Chuẩn bị đường dẫn lưu file nhạc nhận qua đồng bộ / tải YouTube trong `synced/`,
  /// làm sạch tên file và chống path traversal bằng `p.isWithin`.
  Future<String> prepareSyncedAudioPath(String songId, String fileName) async {
    await ensureDirectories();
    final safeName = sanitizeSyncFileName(
      fileName.trim().isEmpty ? '$songId.mp3' : fileName,
    );
    var target = p.join(syncedDir.path, safeName);
    if (await File(target).exists()) {
      final base = p.basenameWithoutExtension(safeName);
      final ext = p.extension(safeName);
      for (var i = 1; i < 1000; i++) {
        final candidate = p.join(syncedDir.path, '${base}_$i$ext');
        if (!await File(candidate).exists()) {
          target = candidate;
          break;
        }
      }
    }
    if (!isWithinDirectory(target, syncedDir.path)) {
      throw const FormatException('Đường dẫn file nhạc không hợp lệ.');
    }
    return target;
  }

  /// Chuẩn bị đường dẫn lưu ảnh bìa trong `artworks/`, chống path traversal.
  Future<String> prepareArtworkPath(String songId) async {
    await ensureDirectories();
    final safeId = sanitizeSyncFileName(songId);
    final target = p.join(
      artworksDir.path,
      '${safeId.isEmpty ? 'art' : safeId}.jpg',
    );
    if (!isWithinDirectory(target, artworksDir.path)) {
      throw const FormatException('Đường dẫn ảnh bìa không hợp lệ.');
    }
    return target;
  }

  /// Áp dụng payload `POST /api/merge` từ `LanSyncClient` trên Android:
  /// thêm bài mới, gộp `isFavorite`/`playCount`/`lastPlayedAtMs`, gộp playlist và lưu lyrics.
  Future<
      ({
        int addedSongs,
        int updatedSongs,
        int mergedPlaylists,
        int savedLyrics
      })> applyRemoteMerge(
    Map<String, dynamic> payload, {
    Map<String, String> uploadedAudioPaths = const {},
    Map<String, String> uploadedArtworkPaths = const {},
  }) async {
    await ensureDirectories();

    var addedSongs = 0;
    var updatedSongs = 0;
    var mergedPlaylists = 0;
    var savedLyrics = 0;

    if (payload['songsToAdd'] is List) {
      for (final raw in payload['songsToAdd'] as List) {
        final item = SyncSongItem.fromJson(raw);
        if (item == null) continue;

        final existing = _songs[item.id];
        var audioPath = uploadedAudioPaths[item.id] ?? existing?.filePath ?? '';
        if (audioPath.isEmpty && item.fileName.isNotEmpty) {
          final fallback =
              p.join(syncedDir.path, sanitizeSyncFileName(item.fileName));
          if (isWithinDirectory(fallback, syncedDir.path) &&
              await File(fallback).exists()) {
            audioPath = fallback;
          }
        }
        final artPath = uploadedArtworkPaths[item.id] ?? existing?.artworkPath;

        _songs[item.id] = PcSong(
          id: item.id,
          title: item.title,
          artist: item.artist,
          album: item.album,
          durationMs: item.durationMs,
          filePath: audioPath,
          artworkPath: artPath,
          addedAtMs: item.addedAtMs > 0
              ? item.addedAtMs
              : (existing?.addedAtMs ?? _clock().millisecondsSinceEpoch),
          isFavorite: (existing?.isFavorite ?? false) || item.isFavorite,
          playCount: max(existing?.playCount ?? 0, item.playCount),
          lastPlayedAtMs:
              _maxNullable(existing?.lastPlayedAtMs, item.lastPlayedAtMs),
        );
        addedSongs++;
      }
    }

    if (payload['songUpdates'] is List) {
      for (final raw in payload['songUpdates'] as List) {
        final u = SyncSongMetadataUpdate.fromJson(raw);
        if (u == null) continue;
        final existing = _songs[u.songId];
        if (existing == null) continue;
        _songs[u.songId] = existing.copyWith(
          isFavorite: existing.isFavorite || u.isFavorite,
          playCount: max(existing.playCount, u.playCount),
          lastPlayedAtMs:
              _maxNullable(existing.lastPlayedAtMs, u.lastPlayedAtMs),
        );
        updatedSongs++;
      }
    }

    if (payload['playlists'] is List) {
      for (final raw in payload['playlists'] as List) {
        final pl = SyncPlaylistItem.fromJson(raw);
        if (pl == null) continue;
        final existing = _playlists[pl.id];
        if (existing != null) {
          _playlists[pl.id] = existing.copyWith(
            songIds: _dedupeIds(pl.songIds),
          );
        } else {
          _playlists[pl.id] = PcPlaylist(
            id: pl.id,
            name: pl.name,
            songIds: _dedupeIds(pl.songIds),
            createdAtMs: pl.createdAtMs > 0
                ? pl.createdAtMs
                : _clock().millisecondsSinceEpoch,
          );
        }
        mergedPlaylists++;
      }
    }

    if (payload['lyrics'] is Map) {
      for (final e in (payload['lyrics'] as Map).entries) {
        if (e.key is! String) continue;
        final entry = LyricsEntry.fromMap(e.value);
        if (entry == null) continue;
        _lyrics[e.key as String] = entry;
        savedLyrics++;
      }
    }

    await save();
    return (
      addedSongs: addedSongs,
      updatedSongs: updatedSongs,
      mergedPlaylists: mergedPlaylists,
      savedLyrics: savedLyrics,
    );
  }

  /// Kiểm tra [targetPath] có nằm bên trong [dirPath] hay không (chuẩn hoá path tuyệt đối).
  static bool isWithinDirectory(String targetPath, String dirPath) {
    final normDir = p.normalize(p.absolute(dirPath));
    final normTarget = p.normalize(p.absolute(targetPath));
    return p.isWithin(normDir, normTarget);
  }
}

int? _asInt(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return null;
}

int? _maxNullable(int? a, int? b) {
  if (a == null) return b;
  if (b == null) return a;
  return max(a, b);
}

List<String> _dedupeIds(List<String> ids) {
  final seen = <String>{};
  return [
    for (final id in ids)
      if (seen.add(id)) id,
  ];
}
