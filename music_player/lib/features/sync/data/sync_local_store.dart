import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import '../../../core/database/hive_boxes.dart';
import '../../../core/storage/app_dirs.dart';
import '../../library/domain/playlist.dart';
import '../../library/domain/song.dart';
import '../../lyrics/domain/lyrics_data.dart';
import '../domain/sync_models.dart';

/// Giao diện trừu tượng hoá truy cập Hive & file cục bộ cho module Đồng bộ LAN,
/// cho phép inject fake/in-memory store khi viết unit test.
abstract class SyncLocalStore {
  Future<SyncManifest> buildManifest();
  Future<String?> getAudioFilePath(String songId);
  Future<String?> getArtworkFilePath(String songId);
  Future<String> prepareDownloadedAudioPath(String fileName, String songId);
  Future<String> prepareDownloadedArtworkPath(String songId);
  Future<void> saveDownloadedSong(
    SyncSongItem item,
    String audioPath,
    String? artworkPath,
  );
  Future<void> applyLocalMerge({
    required List<SyncSongMetadataUpdate> songUpdates,
    required List<SyncPlaylistItem> playlists,
    required Map<String, LyricsEntry> lyrics,
  });
  Future<void> applyServerMerge({
    required List<SyncSongItem> songsToAdd,
    required Map<String, String> uploadedAudioPaths,
    required Map<String, String> uploadedArtworkPaths,
    required List<SyncSongMetadataUpdate> songUpdates,
    required List<SyncPlaylistItem> playlists,
    required Map<String, LyricsEntry> lyrics,
  });
}

class HiveSyncLocalStore implements SyncLocalStore {
  const HiveSyncLocalStore();

  static String resolveDeviceName() {
    try {
      final host = Platform.localHostname.trim();
      if (host.isNotEmpty) return host;
    } catch (_) {}
    return Platform.isAndroid ? 'Android' : Platform.operatingSystem;
  }

  @override
  Future<SyncManifest> buildManifest() async {
    final songs = <SyncSongItem>[];
    for (final s in HiveBoxes.songs.values) {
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

      songs.add(SyncSongItem(
        id: s.id,
        title: s.title,
        artist: s.artist,
        album: s.album,
        durationMs: s.durationMs,
        addedAtMs: s.addedAt.millisecondsSinceEpoch,
        fileName: baseName,
        fileSize: fileSize,
        artworkFileName: artFileName,
        isFavorite: s.isFavorite,
        playCount: s.playCount,
        lastPlayedAtMs: s.lastPlayedAt?.millisecondsSinceEpoch,
        hasAudioFile: hasAudio,
        hasArtwork: hasArtwork,
      ));
    }

    final playlists = HiveBoxes.playlists.values
        .map((pl) => SyncPlaylistItem(
              id: pl.id,
              name: pl.name,
              songIds: [...pl.songIds],
              createdAtMs: pl.createdAt.millisecondsSinceEpoch,
            ))
        .toList();

    final lyrics = <String, LyricsEntry>{};
    for (final key in HiveBoxes.lyrics.keys) {
      if (key is! String) continue;
      final entry = LyricsEntry.fromMap(HiveBoxes.lyrics.get(key));
      if (entry != null) lyrics[key] = entry;
    }

    return SyncManifest(
      deviceName: resolveDeviceName(),
      platform: Platform.operatingSystem,
      generatedAtMs: DateTime.now().millisecondsSinceEpoch,
      songs: songs,
      playlists: playlists,
      lyrics: lyrics,
    );
  }

  @override
  Future<String?> getAudioFilePath(String songId) async {
    final song = HiveBoxes.songs.get(songId);
    if (song == null || song.filePath.isEmpty) return null;
    try {
      return await File(song.filePath).exists() ? song.filePath : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> getArtworkFilePath(String songId) async {
    final song = HiveBoxes.songs.get(songId);
    final art = song?.artworkPath;
    if (art == null || art.isEmpty) return null;
    try {
      return await File(art).exists() ? art : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String> prepareDownloadedAudioPath(
    String fileName,
    String songId,
  ) async {
    final dir = await AppDirs.syncedDir();
    final safeName = sanitizeSyncFileName(
      fileName.trim().isEmpty ? '$songId.mp3' : fileName,
    );
    var target = p.join(dir.path, safeName);
    // Tránh ghi đè file khác đang thuộc về một bài hát khác trong thư viện.
    if (await File(target).exists()) {
      final base = p.basenameWithoutExtension(safeName);
      final ext = p.extension(safeName);
      for (var i = 1; i < 1000; i++) {
        final candidate = p.join(dir.path, '${base}_$i$ext');
        if (!await File(candidate).exists()) {
          target = candidate;
          break;
        }
      }
    }
    if (!isAppOwnedFile(target, dir.path)) {
      throw const FormatException('Đường dẫn file nhạc không hợp lệ.');
    }
    return target;
  }

  @override
  Future<String> prepareDownloadedArtworkPath(String songId) async {
    final dir = await AppDirs.artworkDir();
    final safeId = sanitizeSyncFileName(songId);
    final target = p.join(dir.path, '${safeId.isEmpty ? 'art' : safeId}.jpg');
    if (!isAppOwnedFile(target, dir.path)) {
      throw const FormatException('Đường dẫn ảnh bìa không hợp lệ.');
    }
    return target;
  }

  @override
  Future<void> saveDownloadedSong(
    SyncSongItem item,
    String audioPath,
    String? artworkPath,
  ) async {
    final existing = HiveBoxes.songs.get(item.id);
    final song = Song(
      id: item.id,
      title: item.title,
      artist: item.artist,
      album: item.album,
      filePath: audioPath,
      durationMs: item.durationMs,
      artworkPath: artworkPath ?? existing?.artworkPath,
      addedAt: item.addedAtMs > 0
          ? DateTime.fromMillisecondsSinceEpoch(item.addedAtMs)
          : DateTime.now(),
      isFavorite: existing?.isFavorite ?? item.isFavorite,
      playCount: existing != null
          ? (existing.playCount > item.playCount
              ? existing.playCount
              : item.playCount)
          : item.playCount,
      lastPlayedAt: existing?.lastPlayedAt ??
          (item.lastPlayedAtMs != null
              ? DateTime.fromMillisecondsSinceEpoch(item.lastPlayedAtMs!)
              : null),
    );
    await HiveBoxes.songs.put(song.id, song);
  }

  @override
  Future<void> applyLocalMerge({
    required List<SyncSongMetadataUpdate> songUpdates,
    required List<SyncPlaylistItem> playlists,
    required Map<String, LyricsEntry> lyrics,
  }) async {
    for (final u in songUpdates) {
      final song = HiveBoxes.songs.get(u.songId);
      if (song == null) continue;
      song.isFavorite = u.isFavorite;
      song.playCount = u.playCount;
      if (u.lastPlayedAtMs != null) {
        song.lastPlayedAt =
            DateTime.fromMillisecondsSinceEpoch(u.lastPlayedAtMs!);
      }
      await song.save();
    }

    for (final pl in playlists) {
      final existing = HiveBoxes.playlists.get(pl.id);
      if (existing != null) {
        existing.songIds = [...pl.songIds];
        await existing.save();
      } else {
        await HiveBoxes.playlists.put(
          pl.id,
          Playlist(
            id: pl.id,
            name: pl.name,
            songIds: [...pl.songIds],
            createdAt: pl.createdAtMs > 0
                ? DateTime.fromMillisecondsSinceEpoch(pl.createdAtMs)
                : DateTime.now(),
          ),
        );
      }
    }

    for (final entry in lyrics.entries) {
      await HiveBoxes.lyrics.put(entry.key, entry.value.toMap());
    }
  }

  @override
  Future<void> applyServerMerge({
    required List<SyncSongItem> songsToAdd,
    required Map<String, String> uploadedAudioPaths,
    required Map<String, String> uploadedArtworkPaths,
    required List<SyncSongMetadataUpdate> songUpdates,
    required List<SyncPlaylistItem> playlists,
    required Map<String, LyricsEntry> lyrics,
  }) async {
    final syncedDir = await AppDirs.syncedDir();
    for (final item in songsToAdd) {
      final existing = HiveBoxes.songs.get(item.id);
      var audioPath = uploadedAudioPaths[item.id] ?? existing?.filePath ?? '';
      if (audioPath.isEmpty && item.fileName.isNotEmpty) {
        final fallback =
            p.join(syncedDir.path, sanitizeSyncFileName(item.fileName));
        try {
          if (isAppOwnedFile(fallback, syncedDir.path) &&
              await File(fallback).exists()) {
            audioPath = fallback;
          }
        } catch (e) {
          debugPrint('Kiểm tra file fallback lỗi: $e');
        }
      }
      final artPath = uploadedArtworkPaths[item.id] ?? existing?.artworkPath;
      await saveDownloadedSong(item, audioPath, artPath);
    }

    await applyLocalMerge(
      songUpdates: songUpdates,
      playlists: playlists,
      lyrics: lyrics,
    );
  }
}
