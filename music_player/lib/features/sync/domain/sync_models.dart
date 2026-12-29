import 'dart:math';
import '../../../core/util/vi_normalize.dart';
import '../../lyrics/domain/lyrics_data.dart';

enum SyncDirection { twoWay, pullFromServer, pushToServer }

class SyncDeviceInfo {
  const SyncDeviceInfo({
    required this.deviceName,
    required this.platform,
    required this.host,
    required this.port,
  });

  final String deviceName;
  final String platform;
  final String host;
  final int port;

  Map<String, dynamic> toJson() => {
        'deviceName': deviceName,
        'platform': platform,
        'host': host,
        'port': port,
      };

  static SyncDeviceInfo? fromJson(Object? raw, {String? fallbackHost}) {
    if (raw is! Map) return null;
    final name = raw['deviceName'];
    final platform = raw['platform'];
    final host = raw['host'] is String && (raw['host'] as String).isNotEmpty
        ? raw['host'] as String
        : fallbackHost;
    final portRaw = raw['port'];
    final port =
        portRaw is int ? portRaw : (portRaw is num ? portRaw.toInt() : null);
    if (host == null || host.isEmpty || port == null || port <= 0) return null;
    return SyncDeviceInfo(
      deviceName: name is String && name.trim().isNotEmpty
          ? name.trim()
          : 'Thiết bị Music Player',
      platform: platform is String && platform.trim().isNotEmpty
          ? platform.trim()
          : 'unknown',
      host: host,
      port: port,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SyncDeviceInfo &&
          deviceName == other.deviceName &&
          platform == other.platform &&
          host == other.host &&
          port == other.port;

  @override
  int get hashCode => Object.hash(deviceName, platform, host, port);
}

class SyncSongItem {
  const SyncSongItem({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.durationMs,
    required this.addedAtMs,
    required this.fileName,
    required this.fileSize,
    this.artworkFileName,
    this.isFavorite = false,
    this.playCount = 0,
    this.lastPlayedAtMs,
    this.hasAudioFile = false,
    this.hasArtwork = false,
  });

  final String id;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final int addedAtMs;
  final String fileName;
  final int fileSize;
  final String? artworkFileName;
  final bool isFavorite;
  final int playCount;
  final int? lastPlayedAtMs;
  final bool hasAudioFile;
  final bool hasArtwork;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'album': album,
        'durationMs': durationMs,
        'addedAtMs': addedAtMs,
        'fileName': fileName,
        'fileSize': fileSize,
        if (artworkFileName != null) 'artworkFileName': artworkFileName,
        'isFavorite': isFavorite,
        'playCount': playCount,
        if (lastPlayedAtMs != null) 'lastPlayedAtMs': lastPlayedAtMs,
        'hasAudioFile': hasAudioFile,
        'hasArtwork': hasArtwork,
      };

  static SyncSongItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final title = raw['title'];
    if (id is! String || id.isEmpty || title is! String) return null;
    return SyncSongItem(
      id: id,
      title: title,
      artist: raw['artist'] is String ? raw['artist'] as String : 'Unknown',
      album: raw['album'] is String ? raw['album'] as String : 'Unknown Album',
      durationMs: _asInt(raw['durationMs']) ?? 0,
      addedAtMs: _asInt(raw['addedAtMs']) ?? 0,
      fileName: raw['fileName'] is String ? raw['fileName'] as String : '',
      fileSize: _asInt(raw['fileSize']) ?? 0,
      artworkFileName: raw['artworkFileName'] is String
          ? raw['artworkFileName'] as String
          : null,
      isFavorite: raw['isFavorite'] == true,
      playCount: max(0, _asInt(raw['playCount']) ?? 0),
      lastPlayedAtMs: _asInt(raw['lastPlayedAtMs']),
      hasAudioFile: raw['hasAudioFile'] == true,
      hasArtwork: raw['hasArtwork'] == true,
    );
  }
}

class SyncPlaylistItem {
  const SyncPlaylistItem({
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

  static SyncPlaylistItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    if (id is! String || id.isEmpty || name is! String) return null;
    final ids = raw['songIds'] is List
        ? (raw['songIds'] as List).whereType<String>().toList()
        : <String>[];
    return SyncPlaylistItem(
      id: id,
      name: name,
      songIds: ids,
      createdAtMs: _asInt(raw['createdAtMs']) ?? 0,
    );
  }
}

class SyncManifest {
  const SyncManifest({
    this.version = currentVersion,
    required this.deviceName,
    required this.platform,
    required this.generatedAtMs,
    required this.songs,
    required this.playlists,
    required this.lyrics,
  });

  static const int currentVersion = 1;

  final int version;
  final String deviceName;
  final String platform;
  final int generatedAtMs;
  final List<SyncSongItem> songs;
  final List<SyncPlaylistItem> playlists;
  final Map<String, LyricsEntry> lyrics;

  Map<String, dynamic> toJson() => {
        'version': version,
        'deviceName': deviceName,
        'platform': platform,
        'generatedAtMs': generatedAtMs,
        'songs': songs.map((s) => s.toJson()).toList(),
        'playlists': playlists.map((p) => p.toJson()).toList(),
        'lyrics': {
          for (final e in lyrics.entries) e.key: e.value.toMap(),
        },
      };

  static SyncManifest fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Dữ liệu đồng bộ không đúng định dạng JSON.');
    }
    final version = _asInt(raw['version']);
    if (version == null || version < 1) {
      throw const FormatException('Thiếu phiên bản trong dữ liệu đồng bộ.');
    }
    final songs = <SyncSongItem>[];
    if (raw['songs'] is List) {
      for (final item in raw['songs'] as List) {
        final s = SyncSongItem.fromJson(item);
        if (s != null) songs.add(s);
      }
    }
    final playlists = <SyncPlaylistItem>[];
    if (raw['playlists'] is List) {
      for (final item in raw['playlists'] as List) {
        final p = SyncPlaylistItem.fromJson(item);
        if (p != null) playlists.add(p);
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
    return SyncManifest(
      version: version,
      deviceName: raw['deviceName'] is String &&
              (raw['deviceName'] as String).isNotEmpty
          ? raw['deviceName'] as String
          : 'Thiết bị khác',
      platform:
          raw['platform'] is String && (raw['platform'] as String).isNotEmpty
              ? raw['platform'] as String
              : 'unknown',
      generatedAtMs: _asInt(raw['generatedAtMs']) ?? 0,
      songs: songs,
      playlists: playlists,
      lyrics: lyrics,
    );
  }
}

class SyncSongMetadataUpdate {
  const SyncSongMetadataUpdate({
    required this.songId,
    required this.isFavorite,
    required this.playCount,
    this.lastPlayedAtMs,
  });

  final String songId;
  final bool isFavorite;
  final int playCount;
  final int? lastPlayedAtMs;

  Map<String, dynamic> toJson() => {
        'songId': songId,
        'isFavorite': isFavorite,
        'playCount': playCount,
        if (lastPlayedAtMs != null) 'lastPlayedAtMs': lastPlayedAtMs,
      };

  static SyncSongMetadataUpdate? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final songId = raw['songId'];
    if (songId is! String || songId.isEmpty) return null;
    return SyncSongMetadataUpdate(
      songId: songId,
      isFavorite: raw['isFavorite'] == true,
      playCount: max(0, _asInt(raw['playCount']) ?? 0),
      lastPlayedAtMs: _asInt(raw['lastPlayedAtMs']),
    );
  }
}

class SyncPlan {
  const SyncPlan({
    required this.songsToDownload,
    required this.songsToUpload,
    required this.localSongUpdates,
    required this.remoteSongUpdates,
    required this.playlistsToPull,
    required this.playlistsToPush,
    required this.playlistsToMerge,
    required this.lyricsToPull,
    required this.lyricsToPush,
    this.localToRemoteSongId = const {},
    this.remoteToLocalSongId = const {},
    this.localToRemotePlaylistId = const {},
  });

  final List<SyncSongItem> songsToDownload;
  final List<SyncSongItem> songsToUpload;
  final List<SyncSongMetadataUpdate> localSongUpdates;
  final List<SyncSongMetadataUpdate> remoteSongUpdates;
  final List<SyncPlaylistItem> playlistsToPull;
  final List<SyncPlaylistItem> playlistsToPush;
  final List<SyncPlaylistItem> playlistsToMerge;
  final Map<String, LyricsEntry> lyricsToPull;
  final Map<String, LyricsEntry> lyricsToPush;

  /// Ánh xạ ID bài hát khi khớp chéo theo (title, artist) giữa 2 thiết bị.
  final Map<String, String> localToRemoteSongId;
  final Map<String, String> remoteToLocalSongId;
  final Map<String, String> localToRemotePlaylistId;

  bool get isEmpty =>
      songsToDownload.isEmpty &&
      songsToUpload.isEmpty &&
      localSongUpdates.isEmpty &&
      remoteSongUpdates.isEmpty &&
      playlistsToPull.isEmpty &&
      playlistsToPush.isEmpty &&
      playlistsToMerge.isEmpty &&
      lyricsToPull.isEmpty &&
      lyricsToPush.isEmpty;

  int get totalTransfers => songsToDownload.length + songsToUpload.length;
}

class SyncProgress {
  const SyncProgress({
    required this.stage,
    required this.completed,
    required this.total,
    this.currentItem,
  });

  final String stage;
  final int completed;
  final int total;
  final String? currentItem;
}

class SyncSummary {
  const SyncSummary({
    required this.downloadedSongs,
    required this.uploadedSongs,
    required this.updatedSongs,
    required this.syncedPlaylists,
    required this.syncedLyrics,
    this.errors = const [],
    this.cancelled = false,
  });

  final int downloadedSongs;
  final int uploadedSongs;
  final int updatedSongs;
  final int syncedPlaylists;
  final int syncedLyrics;
  final List<String> errors;
  final bool cancelled;
}

/// Lập kế hoạch đồng bộ giữa [local] và [remote] theo [direction].
/// Khớp bài theo `id` hoặc cặp chuẩn hóa `(title, artist)` để tránh nhân bản bài trùng.
SyncPlan computeSyncPlan({
  required SyncManifest local,
  required SyncManifest remote,
  required SyncDirection direction,
}) {
  final localById = {for (final s in local.songs) s.id: s};
  final localByKey = <String, SyncSongItem>{};
  for (final s in local.songs) {
    final key = _songMatchKey(s.title, s.artist);
    if (key != null) localByKey.putIfAbsent(key, () => s);
  }

  final matchedLocalIds = <String>{};
  final localToRemoteSongId = <String, String>{};
  final remoteToLocalSongId = <String, String>{};

  final songsToDownload = <SyncSongItem>[];
  final songsToUpload = <SyncSongItem>[];
  final localSongUpdates = <SyncSongMetadataUpdate>[];
  final remoteSongUpdates = <SyncSongMetadataUpdate>[];

  for (final rSong in remote.songs) {
    SyncSongItem? lSong = localById[rSong.id];
    if (lSong == null) {
      final key = _songMatchKey(rSong.title, rSong.artist);
      if (key != null) {
        final candidate = localByKey[key];
        if (candidate != null && !matchedLocalIds.contains(candidate.id)) {
          lSong = candidate;
        }
      }
    }

    if (lSong == null) {
      if (direction != SyncDirection.pushToServer && rSong.hasAudioFile) {
        songsToDownload.add(rSong);
      }
      continue;
    }

    matchedLocalIds.add(lSong.id);
    localToRemoteSongId[lSong.id] = rSong.id;
    remoteToLocalSongId[rSong.id] = lSong.id;

    // Một bên đã có metadata nhưng chưa có file audio thực tế -> bù file nếu chiều cho phép.
    if (!lSong.hasAudioFile &&
        rSong.hasAudioFile &&
        direction != SyncDirection.pushToServer) {
      songsToDownload.add(rSong);
    } else if (lSong.hasAudioFile &&
        !rSong.hasAudioFile &&
        direction != SyncDirection.pullFromServer) {
      songsToUpload.add(lSong);
    }

    final mergedFav = lSong.isFavorite || rSong.isFavorite;
    final mergedCount = max(lSong.playCount, rSong.playCount);
    final mergedLastPlayed =
        _maxNullable(lSong.lastPlayedAtMs, rSong.lastPlayedAtMs);

    if (direction != SyncDirection.pushToServer &&
        (mergedFav != lSong.isFavorite ||
            mergedCount != lSong.playCount ||
            mergedLastPlayed != lSong.lastPlayedAtMs)) {
      localSongUpdates.add(SyncSongMetadataUpdate(
        songId: lSong.id,
        isFavorite: mergedFav,
        playCount: mergedCount,
        lastPlayedAtMs: mergedLastPlayed,
      ));
    }

    if (direction != SyncDirection.pullFromServer &&
        (mergedFav != rSong.isFavorite ||
            mergedCount != rSong.playCount ||
            mergedLastPlayed != rSong.lastPlayedAtMs)) {
      remoteSongUpdates.add(SyncSongMetadataUpdate(
        songId: rSong.id,
        isFavorite: mergedFav,
        playCount: mergedCount,
        lastPlayedAtMs: mergedLastPlayed,
      ));
    }
  }

  for (final lSong in local.songs) {
    if (matchedLocalIds.contains(lSong.id)) continue;
    if (direction != SyncDirection.pullFromServer && lSong.hasAudioFile) {
      songsToUpload.add(lSong);
    }
  }

  // ── Playlists ───────────────────────────────────────────────────────────────
  final localPlById = {for (final p in local.playlists) p.id: p};
  final localPlByName = <String, SyncPlaylistItem>{};
  for (final p in local.playlists) {
    final key = foldVietnamese(p.name);
    if (key.isNotEmpty) localPlByName.putIfAbsent(key, () => p);
  }

  final matchedLocalPlIds = <String>{};
  final localToRemotePlaylistId = <String, String>{};
  final playlistsToPull = <SyncPlaylistItem>[];
  final playlistsToPush = <SyncPlaylistItem>[];
  final playlistsToMerge = <SyncPlaylistItem>[];

  for (final rPl in remote.playlists) {
    var lPl = localPlById[rPl.id];
    if (lPl == null) {
      final nameKey = foldVietnamese(rPl.name);
      if (nameKey.isNotEmpty) {
        final candidate = localPlByName[nameKey];
        if (candidate != null && !matchedLocalPlIds.contains(candidate.id)) {
          lPl = candidate;
        }
      }
    }

    if (lPl == null) {
      if (direction != SyncDirection.pushToServer) {
        playlistsToPull.add(SyncPlaylistItem(
          id: rPl.id,
          name: rPl.name,
          songIds: _mapAndDedupeIds(rPl.songIds, remoteToLocalSongId),
          createdAtMs: rPl.createdAtMs,
        ));
      }
      continue;
    }

    matchedLocalPlIds.add(lPl.id);
    localToRemotePlaylistId[lPl.id] = rPl.id;

    final remoteIdsInLocal = _mapAndDedupeIds(rPl.songIds, remoteToLocalSongId);
    final mergedForLocal = _mergeUniqueIds(lPl.songIds, remoteIdsInLocal);
    final mergedForRemote =
        _mapAndDedupeIds(mergedForLocal, localToRemoteSongId);
    final remoteNormIds = _dedupeIds(rPl.songIds);

    final localChanged = !_listEquals(mergedForLocal, lPl.songIds);
    final remoteChanged = !_listEquals(mergedForRemote, remoteNormIds);

    if (!localChanged && !remoteChanged) continue;

    switch (direction) {
      case SyncDirection.twoWay:
        playlistsToMerge.add(SyncPlaylistItem(
          id: lPl.id,
          name: lPl.name,
          songIds: mergedForLocal,
          createdAtMs: lPl.createdAtMs,
        ));
      case SyncDirection.pullFromServer:
        if (localChanged) {
          playlistsToPull.add(SyncPlaylistItem(
            id: lPl.id,
            name: lPl.name,
            songIds: mergedForLocal,
            createdAtMs: lPl.createdAtMs,
          ));
        }
      case SyncDirection.pushToServer:
        if (remoteChanged) {
          playlistsToPush.add(SyncPlaylistItem(
            id: rPl.id,
            name: rPl.name,
            songIds: mergedForRemote,
            createdAtMs: rPl.createdAtMs,
          ));
        }
    }
  }

  for (final lPl in local.playlists) {
    if (matchedLocalPlIds.contains(lPl.id)) continue;
    if (direction != SyncDirection.pullFromServer) {
      playlistsToPush.add(SyncPlaylistItem(
        id: lPl.id,
        name: lPl.name,
        songIds: _mapAndDedupeIds(lPl.songIds, localToRemoteSongId),
        createdAtMs: lPl.createdAtMs,
      ));
    }
  }

  // ── Lyrics ──────────────────────────────────────────────────────────────────
  final lyricsToPull = <String, LyricsEntry>{};
  final lyricsToPush = <String, LyricsEntry>{};

  for (final entry in remote.lyrics.entries) {
    final rSongId = entry.key;
    final rLyrics = entry.value;
    final lSongId = remoteToLocalSongId[rSongId] ?? rSongId;
    final lLyrics = local.lyrics[lSongId];

    if (lLyrics == null) {
      if (direction != SyncDirection.pushToServer) {
        lyricsToPull[lSongId] = rLyrics;
      }
      continue;
    }

    if (_lyricsEqual(lLyrics, rLyrics)) continue;

    final winner = _comparePreferredLyrics(lLyrics, rLyrics);
    switch (direction) {
      case SyncDirection.twoWay:
        if (winner > 0) {
          lyricsToPull[lSongId] = rLyrics;
        } else if (winner < 0) {
          lyricsToPush[rSongId] = lLyrics;
        }
      case SyncDirection.pullFromServer:
        if (winner >= 0) {
          lyricsToPull[lSongId] = rLyrics;
        }
      case SyncDirection.pushToServer:
        if (winner <= 0) {
          lyricsToPush[rSongId] = lLyrics;
        }
    }
  }

  for (final entry in local.lyrics.entries) {
    final lSongId = entry.key;
    final rSongId = localToRemoteSongId[lSongId] ?? lSongId;
    if (remote.lyrics.containsKey(rSongId)) continue;
    if (direction != SyncDirection.pullFromServer) {
      lyricsToPush[rSongId] = entry.value;
    }
  }

  return SyncPlan(
    songsToDownload: songsToDownload,
    songsToUpload: songsToUpload,
    localSongUpdates: localSongUpdates,
    remoteSongUpdates: remoteSongUpdates,
    playlistsToPull: playlistsToPull,
    playlistsToPush: playlistsToPush,
    playlistsToMerge: playlistsToMerge,
    lyricsToPull: lyricsToPull,
    lyricsToPush: lyricsToPush,
    localToRemoteSongId: localToRemoteSongId,
    remoteToLocalSongId: remoteToLocalSongId,
    localToRemotePlaylistId: localToRemotePlaylistId,
  );
}

final _forbiddenPathChars = RegExp(r'[<>:"/\\|?*\x00-\x1F]');
final _multiUnderscore = RegExp(r'_+');

/// Làm sạch tên file nhận qua mạng LAN để an toàn trên cả Windows và Android,
/// loại bỏ thành phần thư mục và `..`.
String sanitizeSyncFileName(String name) {
  var cleaned = name.trim();
  // Cắt phần thư mục theo cả `/` và `\` bất kể hệ điều hành đang chạy.
  final lastSlash = max(cleaned.lastIndexOf('/'), cleaned.lastIndexOf('\\'));
  if (lastSlash >= 0) {
    cleaned = cleaned.substring(lastSlash + 1);
  }
  // Windows không cho phép tên file kết thúc bằng dấu cách hoặc dấu chấm.
  cleaned = cleaned.replaceAll(RegExp(r'[\s.]+$'), '').trim();
  cleaned = cleaned.replaceAll('..', '_');
  cleaned = cleaned.replaceAll(_forbiddenPathChars, '_');
  cleaned = cleaned.replaceAll(_multiUnderscore, '_');
  cleaned = cleaned.replaceAll(RegExp(r'[\s.]+$'), '').trim();
  if (cleaned.isEmpty) return 'song';
  if (cleaned.length > 180) {
    final dot = cleaned.lastIndexOf('.');
    if (dot > 0 && cleaned.length - dot <= 12) {
      final ext = cleaned.substring(dot);
      cleaned = '${cleaned.substring(0, 180 - ext.length)}$ext';
    } else {
      cleaned = cleaned.substring(0, 180);
    }
  }
  return cleaned;
}

/// Tạo mã PIN 6 chữ số ngẫu nhiên dùng `Random.secure()`.
String generateSyncPin([Random? random]) {
  final rng = random ?? Random.secure();
  return rng.nextInt(1000000).toString().padLeft(6, '0');
}

int? _asInt(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return null;
}

String? _songMatchKey(String title, String artist) {
  final t = foldVietnamese(title);
  if (t.isEmpty) return null;
  final a = foldVietnamese(artist);
  return '$t\u0000$a';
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

List<String> _mapAndDedupeIds(List<String> ids, Map<String, String> mapping) {
  final seen = <String>{};
  return [
    for (final id in ids)
      if (seen.add(mapping[id] ?? id)) mapping[id] ?? id,
  ];
}

List<String> _mergeUniqueIds(List<String> primary, List<String> secondary) {
  final seen = <String>{};
  final out = <String>[];
  for (final id in primary) {
    if (seen.add(id)) out.add(id);
  }
  for (final id in secondary) {
    if (seen.add(id)) out.add(id);
  }
  return out;
}

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _lyricsEqual(LyricsEntry a, LyricsEntry b) =>
    a.raw == b.raw &&
    a.offsetMs == b.offsetMs &&
    a.useSynced == b.useSynced &&
    a.source == b.source &&
    a.lrcDurationSec == b.lrcDurationSec;

final _lrcTimestampRe = RegExp(r'\[\d{1,3}:\d{2}(?:[.:]\d{1,3})?\]');

bool _hasSyncedLyrics(LyricsEntry entry) =>
    entry.useSynced && _lrcTimestampRe.hasMatch(entry.raw);

/// Trả về `-1` nếu ưu tiên [local], `1` nếu ưu tiên [remote], `0` nếu ngang nhau.
int _comparePreferredLyrics(LyricsEntry local, LyricsEntry remote) {
  final lTime = local.updatedAtMs;
  final rTime = remote.updatedAtMs;
  if (lTime != null && rTime != null && lTime != rTime) {
    return rTime > lTime ? 1 : -1;
  }
  final lSynced = _hasSyncedLyrics(local);
  final rSynced = _hasSyncedLyrics(remote);
  if (lSynced != rSynced) {
    return rSynced ? 1 : -1;
  }
  if (lTime == null && rTime != null) return 1;
  if (lTime != null && rTime == null) return -1;
  return 0;
}
