import 'dart:convert';
import 'dart:io';
import 'package:archive/archive_io.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../../../core/ai/ai_settings.dart';
import '../../../core/database/hive_boxes.dart';
import '../../../core/storage/app_dirs.dart';
import '../../lyrics/domain/lyrics_data.dart';
import '../domain/backup_manifest.dart';

class RestoreResult {
  const RestoreResult({
    required this.songsRestored,
    required this.playlistsRestored,
    required this.lyricsRestored,
    required this.missingYoutubeSongs,
  });

  final int songsRestored;
  final int playlistsRestored;
  final int lyricsRestored;
  final List<BackupSongRecord> missingYoutubeSongs;
}

class BackupStats {
  const BackupStats({
    required this.songCount,
    required this.playlistCount,
    required this.lyricsCount,
    required this.mediaBytes,
  });

  final int songCount;
  final int playlistCount;
  final int lyricsCount;
  final int mediaBytes;

  String get mediaSizeLabel {
    if (mediaBytes < 1024 * 1024) {
      return '${(mediaBytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(mediaBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class BackupService {
  static const _manifestEntryName = 'backup.json';

  Future<BackupStats> getStats() async {
    var totalBytes = 0;
    try {
      final dirs = [await AppDirs.musicDir(), await AppDirs.artworkDir()];
      for (final d in dirs) {
        if (!d.existsSync()) continue;
        await for (final entity in d.list(recursive: true, followLinks: false)) {
          if (entity is File) {
            totalBytes += await entity.length();
          }
        }
      }
    } catch (e) {
      debugPrint('Tính dung lượng backup lỗi: $e');
    }
    return BackupStats(
      songCount: HiveBoxes.songs.length,
      playlistCount: HiveBoxes.playlists.length,
      lyricsCount: HiveBoxes.lyrics.length,
      mediaBytes: totalBytes,
    );
  }

  Future<BackupManifest> _buildManifest({required bool includesMedia}) async {
    final musicDir = await AppDirs.musicDir();
    final artworkDir = await AppDirs.artworkDir();

    final songs = <BackupSongRecord>[];
    for (final s in HiveBoxes.songs.values) {
      String? audioRel;
      if (isAppOwnedFile(s.filePath, musicDir.path)) {
        audioRel = p.relative(s.filePath, from: musicDir.path).replaceAll('\\', '/');
      }
      String? artName;
      if (s.artworkPath != null && isAppOwnedFile(s.artworkPath!, artworkDir.path)) {
        artName = p.basename(s.artworkPath!);
      }
      songs.add(BackupSongRecord(
        id: s.id,
        title: s.title,
        artist: s.artist,
        album: s.album,
        durationMs: s.durationMs,
        addedAtMs: s.addedAt.millisecondsSinceEpoch,
        audioRelPath: audioRel,
        artworkFileName: artName,
        originalFilePath: s.filePath,
        isFavorite: s.isFavorite,
        playCount: s.playCount,
        lastPlayedAtMs: s.lastPlayedAt?.millisecondsSinceEpoch,
      ));
    }

    final playlists = HiveBoxes.playlists.values
        .map((pl) => BackupPlaylistRecord(
              id: pl.id,
              name: pl.name,
              songIds: [...pl.songIds],
              createdAtMs: pl.createdAt.millisecondsSinceEpoch,
            ))
        .toList();

    final lyrics = <String, LyricsEntry>{};
    for (final k in HiveBoxes.lyrics.keys) {
      if (k is! String) continue;
      final entry = LyricsEntry.fromMap(HiveBoxes.lyrics.get(k));
      if (entry != null) lyrics[k] = entry;
    }

    final aiSettings = AiSettings.fromMap(HiveBoxes.settings.get('ai_settings'));

    return BackupManifest(
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
      includesMedia: includesMedia,
      songs: songs,
      playlists: playlists,
      lyrics: lyrics,
      aiSettings: aiSettings,
    );
  }

  /// Sao lưu nhanh (< 1MB) thành file `.json` qua hộp thoại lưu file của hệ thống.
  /// Trả về đường dẫn đã lưu hoặc `null` nếu người dùng huỷ.
  Future<String?> exportJsonBackup({bool includeApiKey = false}) async {
    final manifest = await _buildManifest(includesMedia: false);
    final jsonStr = const JsonEncoder.withIndent('  ')
        .convert(manifest.toJson(includeApiKey: includeApiKey));
    final bytes = Uint8List.fromList(utf8.encode(jsonStr));
    final fileName = 'MusicPlayer_backup_${_stamp()}.json';

    final saved = await FilePicker.saveFile(
      dialogTitle: 'Lưu bản sao lưu nhanh',
      fileName: fileName,
      bytes: bytes,
    );
    return saved?.toString();
  }

  /// Sao lưu đầy đủ (.zip gồm `backup.json` + nhạc trong `MusicPlayer/` + ảnh bìa).
  /// Dùng chế độ STORE (không nén lại file `.m4a`/`.jpg`) để chạy cực nhanh.
  Future<String?> exportFullZipBackup({
    bool includeApiKey = false,
    void Function(double progress, String label)? onProgress,
  }) async {
    final tmpDir = await getTemporaryDirectory();
    final tmpZip = File(p.join(tmpDir.path, 'music_player_full_${_stamp()}.zip'));
    final tmpJson = File(p.join(tmpDir.path, 'backup_${_stamp()}.json'));

    try {
      onProgress?.call(0.05, 'Đang thu thập dữ liệu...');
      final manifest = await _buildManifest(includesMedia: true);
      final jsonStr = const JsonEncoder.withIndent('  ')
          .convert(manifest.toJson(includeApiKey: includeApiKey));
      await tmpJson.writeAsString(jsonStr, encoding: utf8);

      final musicDir = await AppDirs.musicDir();
      final artworkDir = await AppDirs.artworkDir();

      final entries = <({File file, String zipPath})>[];
      if (musicDir.existsSync()) {
        await for (final e in musicDir.list(recursive: true, followLinks: false)) {
          if (e is File) {
            final rel = p.relative(e.path, from: musicDir.path).replaceAll('\\', '/');
            entries.add((file: e, zipPath: 'music/$rel'));
          }
        }
      }
      if (artworkDir.existsSync()) {
        await for (final e in artworkDir.list(recursive: false, followLinks: false)) {
          if (e is File) {
            entries.add((file: e, zipPath: 'artworks/${p.basename(e.path)}'));
          }
        }
      }

      final encoder = ZipFileEncoder();
      encoder.create(tmpZip.path, level: Deflate.NO_COMPRESSION);
      await encoder.addFile(tmpJson, _manifestEntryName);

      final total = entries.length;
      for (var i = 0; i < total; i++) {
        final item = entries[i];
        onProgress?.call(
          0.1 + 0.8 * ((i + 1) / (total == 0 ? 1 : total)),
          'Đang đóng gói (${i + 1}/$total): ${p.basename(item.file.path)}',
        );
        await encoder.addFile(item.file, item.zipPath);
      }
      encoder.close();

      onProgress?.call(0.95, 'Chọn nơi lưu file sao lưu...');
      final bytes = await tmpZip.readAsBytes();
      final fileName = 'MusicPlayer_full_${_stamp()}.zip';
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Lưu bản sao lưu đầy đủ (.zip)',
        fileName: fileName,
        bytes: bytes,
      );
      return saved?.toString();
    } finally {
      if (tmpJson.existsSync()) await tmpJson.delete();
      if (tmpZip.existsSync()) await tmpZip.delete();
    }
  }

  /// Mở hộp thoại chọn file `.json` hoặc `.zip` để xem trước trước khi phục hồi.
  Future<({String filePath, BackupManifest manifest})?> pickAndInspectBackup() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json', 'zip'],
    );
    if (files.isEmpty || files.first.path == null) return null;
    final path = files.first.path!;
    final manifest = await inspectBackup(path);
    return (filePath: path, manifest: manifest);
  }

  /// Đọc nhanh `BackupManifest` từ file `.json` hoặc `.zip`.
  Future<BackupManifest> inspectBackup(String filePath) async {
    if (filePath.toLowerCase().endsWith('.zip')) {
      final input = InputFileStream(filePath);
      try {
        final archive = ZipDecoder().decodeBuffer(input);
        final entry = archive.findFile(_manifestEntryName);
        if (entry == null) {
          throw const FormatException('File .zip không chứa backup.json hợp lệ.');
        }
        final text = utf8.decode(entry.content as List<int>);
        return BackupManifest.fromJson(jsonDecode(text));
      } finally {
        await input.close();
      }
    }
    final text = await File(filePath).readAsString(encoding: utf8);
    return BackupManifest.fromJson(jsonDecode(text));
  }

  /// Phục hồi dữ liệu (và file nhạc/ảnh bìa nếu là `.zip`) vào Hive & thư mục app.
  Future<RestoreResult> restoreBackup(
    String filePath, {
    required RestoreMode mode,
    void Function(double progress, String label)? onProgress,
  }) async {
    final musicDir = await AppDirs.musicDir();
    final artworkDir = await AppDirs.artworkDir();

    onProgress?.call(0.05, 'Đang đọc bản sao lưu...');
    final manifest = await inspectBackup(filePath);

    // 1. Nếu là file .zip, giải nén nhạc & ảnh bìa về thư mục app
    if (filePath.toLowerCase().endsWith('.zip')) {
      final input = InputFileStream(filePath);
      try {
        final archive = ZipDecoder().decodeBuffer(input);
        final mediaFiles = archive.files
            .where((f) => f.isFile && (f.name.startsWith('music/') || f.name.startsWith('artworks/')))
            .toList();
        final total = mediaFiles.length;
        for (var i = 0; i < total; i++) {
          final f = mediaFiles[i];
          onProgress?.call(
            0.1 + 0.7 * ((i + 1) / (total == 0 ? 1 : total)),
            'Đang giải nén (${i + 1}/$total)...',
          );
          final target = f.name.startsWith('music/')
              ? p.join(musicDir.path, f.name.substring('music/'.length))
              : p.join(artworkDir.path, f.name.substring('artworks/'.length));
          // Chống path traversal
          final baseDir = f.name.startsWith('music/') ? musicDir.path : artworkDir.path;
          if (!isAppOwnedFile(target, baseDir)) continue;
          final outFile = File(target);
          if (mode == RestoreMode.merge && outFile.existsSync()) continue;
          await outFile.parent.create(recursive: true);
          await outFile.writeAsBytes(f.content as List<int>);
        }
      } finally {
        await input.close();
      }
    }

    onProgress?.call(0.85, 'Đang khôi phục thư viện, playlist & lời Karaoke...');
    final plan = buildRestorePlan(
      manifest: manifest,
      mode: mode,
      existingSongIds: HiveBoxes.songs.keys.whereType<String>().toSet(),
      existingPlaylistIds: HiveBoxes.playlists.keys.whereType<String>().toSet(),
      existingLyricIds: HiveBoxes.lyrics.keys.whereType<String>().toSet(),
      resolveAudioPath: (r) {
        if (r.audioRelPath != null && r.audioRelPath!.isNotEmpty) {
          return p.join(musicDir.path, r.audioRelPath!);
        }
        return r.originalFilePath;
      },
      resolveArtworkPath: (r) {
        if (r.artworkFileName != null && r.artworkFileName!.isNotEmpty) {
          final path = p.join(artworkDir.path, r.artworkFileName!);
          if (File(path).existsSync()) return path;
        }
        return null;
      },
      fileExists: (path) => File(path).existsSync(),
    );

    if (mode == RestoreMode.replace) {
      await HiveBoxes.songs.clear();
      await HiveBoxes.playlists.clear();
      await HiveBoxes.lyrics.clear();
    }

    for (final s in plan.songsToPut) {
      await HiveBoxes.songs.put(s.id, s);
    }
    for (final pl in plan.playlistsToPut) {
      await HiveBoxes.playlists.put(pl.id, pl);
    }
    for (final e in plan.lyricsToPut.entries) {
      await HiveBoxes.lyrics.put(e.key, e.value.toMap());
    }

    if (manifest.aiSettings != null) {
      final cur = AiSettings.fromMap(HiveBoxes.settings.get('ai_settings'));
      final restoredAi = manifest.aiSettings!;
      final merged = cur.copyWith(
        apiKey: restoredAi.hasApiKey ? restoredAi.apiKey : cur.apiKey,
        model: restoredAi.model,
        autoCleanOnDownload: restoredAi.autoCleanOnDownload,
        verifyWithAudio: restoredAi.verifyWithAudio,
      );
      await HiveBoxes.settings.put('ai_settings', merged.toMap());
    }

    onProgress?.call(1.0, 'Hoàn tất!');
    return RestoreResult(
      songsRestored: plan.songsToPut.length,
      playlistsRestored: plan.playlistsToPut.length,
      lyricsRestored: plan.lyricsToPut.length,
      missingYoutubeSongs: plan.missingYoutubeSongs,
    );
  }

  String _stamp() {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}';
  }
}
