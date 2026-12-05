import '../../../core/ai/ai_settings.dart';
import '../../library/domain/playlist.dart';
import '../../library/domain/song.dart';
import '../../lyrics/domain/lyrics_data.dart';

enum RestoreMode { merge, replace }

/// Bản ghi bài hát trong file backup JSON (đường dẫn file lưu dạng tên tương đối
/// để khôi phục sang máy mới không bị lệch đường dẫn tuyệt đối).
class BackupSongRecord {
  const BackupSongRecord({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.durationMs,
    required this.addedAtMs,
    this.audioRelPath,
    this.artworkFileName,
    this.originalFilePath = '',
    this.isFavorite = false,
    this.playCount = 0,
    this.lastPlayedAtMs,
  });

  final String id;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final int addedAtMs;

  /// Đường dẫn tương đối bên trong `MusicPlayer/` (vd: `ten_bai.abc123.m4a` hoặc `imported/a.mp3`).
  final String? audioRelPath;
  final String? artworkFileName;
  final String originalFilePath;

  /// Thêm ở v3; bản sao lưu cũ không có nên khi đọc mặc định false/0/null.
  final bool isFavorite;
  final int playCount;
  final int? lastPlayedAtMs;

  bool get isYoutube => album == 'YouTube' && RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(id);

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'album': album,
        'durationMs': durationMs,
        'addedAtMs': addedAtMs,
        if (audioRelPath != null) 'audioRelPath': audioRelPath,
        if (artworkFileName != null) 'artworkFileName': artworkFileName,
        'originalFilePath': originalFilePath,
        if (isFavorite) 'isFavorite': true,
        if (playCount > 0) 'playCount': playCount,
        if (lastPlayedAtMs != null) 'lastPlayedAtMs': lastPlayedAtMs,
      };

  static BackupSongRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final title = raw['title'];
    if (id is! String || id.isEmpty || title is! String) return null;
    return BackupSongRecord(
      id: id,
      title: title,
      artist: raw['artist'] is String ? raw['artist'] as String : 'Unknown',
      album: raw['album'] is String ? raw['album'] as String : 'Unknown Album',
      durationMs: raw['durationMs'] is int ? raw['durationMs'] as int : 0,
      addedAtMs: raw['addedAtMs'] is int
          ? raw['addedAtMs'] as int
          : DateTime.now().millisecondsSinceEpoch,
      audioRelPath: raw['audioRelPath'] is String ? raw['audioRelPath'] as String : null,
      artworkFileName:
          raw['artworkFileName'] is String ? raw['artworkFileName'] as String : null,
      originalFilePath:
          raw['originalFilePath'] is String ? raw['originalFilePath'] as String : '',
      isFavorite: raw['isFavorite'] == true,
      playCount: raw['playCount'] is int && (raw['playCount'] as int) > 0
          ? raw['playCount'] as int
          : 0,
      lastPlayedAtMs: raw['lastPlayedAtMs'] is int ? raw['lastPlayedAtMs'] as int : null,
    );
  }
}

class BackupPlaylistRecord {
  const BackupPlaylistRecord({
    required this.id,
    required this.name,
    required this.songIds,
    required this.createdAtMs,
  });

  final String id;
  final String name;
  final List<String> songIds;
  final int createdAtMs;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'songIds': songIds,
        'createdAtMs': createdAtMs,
      };

  static BackupPlaylistRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    if (id is! String || id.isEmpty || name is! String) return null;
    final ids = raw['songIds'] is List
        ? (raw['songIds'] as List).whereType<String>().toList()
        : <String>[];
    return BackupPlaylistRecord(
      id: id,
      name: name,
      songIds: ids,
      createdAtMs: raw['createdAtMs'] is int
          ? raw['createdAtMs'] as int
          : DateTime.now().millisecondsSinceEpoch,
    );
  }

  Playlist toPlaylist() => Playlist(
        id: id,
        name: name,
        songIds: [...songIds],
        createdAt: DateTime.fromMillisecondsSinceEpoch(createdAtMs),
      );
}

/// Toàn bộ dữ liệu cấu trúc trong file sao lưu `MusicPlayer_backup_*.json` (hoặc `backup.json` trong `.zip`).
class BackupManifest {
  const BackupManifest({
    this.version = currentVersion,
    required this.createdAtMs,
    required this.includesMedia,
    required this.songs,
    required this.playlists,
    required this.lyrics,
    this.aiSettings,
  });

  static const currentVersion = 1;

  final int version;
  final int createdAtMs;
  final bool includesMedia;
  final List<BackupSongRecord> songs;
  final List<BackupPlaylistRecord> playlists;
  final Map<String, LyricsEntry> lyrics;
  final AiSettings? aiSettings;

  DateTime get createdAt => DateTime.fromMillisecondsSinceEpoch(createdAtMs);

  Map<String, dynamic> toJson({bool includeApiKey = false}) => {
        'version': version,
        'createdAtMs': createdAtMs,
        'includesMedia': includesMedia,
        'songs': songs.map((s) => s.toJson()).toList(),
        'playlists': playlists.map((p) => p.toJson()).toList(),
        'lyrics': {
          for (final e in lyrics.entries) e.key: e.value.toMap(),
        },
        if (aiSettings != null)
          'aiSettings': aiSettings!.toMap(includeApiKey: includeApiKey),
      };

  static BackupManifest fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('File sao lưu không đúng định dạng JSON.');
    }
    final version = raw['version'];
    if (version is! int || version < 1) {
      throw const FormatException('Thiếu phiên bản trong file sao lưu.');
    }
    final createdAtMs = raw['createdAtMs'] is int
        ? raw['createdAtMs'] as int
        : DateTime.now().millisecondsSinceEpoch;
    final includesMedia = raw['includesMedia'] is bool
        ? raw['includesMedia'] as bool
        : false;

    final songs = <BackupSongRecord>[];
    if (raw['songs'] is List) {
      for (final item in raw['songs'] as List) {
        final r = BackupSongRecord.fromJson(item);
        if (r != null) songs.add(r);
      }
    }

    final playlists = <BackupPlaylistRecord>[];
    if (raw['playlists'] is List) {
      for (final item in raw['playlists'] as List) {
        final r = BackupPlaylistRecord.fromJson(item);
        if (r != null) playlists.add(r);
      }
    }

    final lyrics = <String, LyricsEntry>{};
    if (raw['lyrics'] is Map) {
      for (final e in (raw['lyrics'] as Map).entries) {
        if (e.key is! String) continue;
        final entry = LyricsEntry.fromMap(e.value);
        if (entry != null) lyrics[e.key as String] = entry;
      }
    }

    final aiSettings = raw['aiSettings'] is Map
        ? AiSettings.fromMap(raw['aiSettings'])
        : null;

    return BackupManifest(
      version: version,
      createdAtMs: createdAtMs,
      includesMedia: includesMedia,
      songs: songs,
      playlists: playlists,
      lyrics: lyrics,
      aiSettings: aiSettings,
    );
  }
}

/// Kế hoạch khôi phục thuần Dart (dễ kiểm thử Merge vs Replace).
class RestorePlan {
  const RestorePlan({
    required this.songsToPut,
    required this.playlistsToPut,
    required this.lyricsToPut,
    required this.missingYoutubeSongs,
  });

  final List<Song> songsToPut;
  final List<Playlist> playlistsToPut;
  final Map<String, LyricsEntry> lyricsToPut;

  /// Các bài YouTube trong bản backup nhưng máy hiện tại chưa có file âm thanh.
  final List<BackupSongRecord> missingYoutubeSongs;
}

RestorePlan buildRestorePlan({
  required BackupManifest manifest,
  required RestoreMode mode,
  required Set<String> existingSongIds,
  required Set<String> existingPlaylistIds,
  required Set<String> existingLyricIds,
  required String Function(BackupSongRecord r) resolveAudioPath,
  required String? Function(BackupSongRecord r) resolveArtworkPath,
  required bool Function(String path) fileExists,
}) {
  final songsToPut = <Song>[];
  final missingYoutube = <BackupSongRecord>[];

  for (final r in manifest.songs) {
    final resolvedAudio = resolveAudioPath(r);
    final hasFile = resolvedAudio.isNotEmpty && fileExists(resolvedAudio);
    if (!hasFile && r.isYoutube) {
      missingYoutube.add(r);
    }
    if (mode == RestoreMode.merge && existingSongIds.contains(r.id)) {
      continue;
    }
    songsToPut.add(Song(
      id: r.id,
      title: r.title,
      artist: r.artist,
      album: r.album,
      filePath: resolvedAudio,
      durationMs: r.durationMs,
      artworkPath: resolveArtworkPath(r),
      addedAt: DateTime.fromMillisecondsSinceEpoch(r.addedAtMs),
      isFavorite: r.isFavorite,
      playCount: r.playCount,
      lastPlayedAt: r.lastPlayedAtMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(r.lastPlayedAtMs!),
    ));
  }

  final playlistsToPut = <Playlist>[];
  for (final p in manifest.playlists) {
    if (mode == RestoreMode.merge && existingPlaylistIds.contains(p.id)) {
      continue;
    }
    playlistsToPut.add(p.toPlaylist());
  }

  final lyricsToPut = <String, LyricsEntry>{};
  for (final e in manifest.lyrics.entries) {
    if (mode == RestoreMode.merge && existingLyricIds.contains(e.key)) {
      continue;
    }
    lyricsToPut[e.key] = e.value;
  }

  return RestorePlan(
    songsToPut: songsToPut,
    playlistsToPut: playlistsToPut,
    lyricsToPut: lyricsToPut,
    missingYoutubeSongs: missingYoutube,
  );
}
