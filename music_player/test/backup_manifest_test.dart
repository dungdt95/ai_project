import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/core/ai/ai_settings.dart';
import 'package:music_player/features/backup/domain/backup_manifest.dart';
import 'package:music_player/features/lyrics/domain/lyrics_data.dart';

void main() {
  BackupManifest sampleManifest() => const BackupManifest(
        createdAtMs: 1700000000000,
        includesMedia: false,
        songs: [
          BackupSongRecord(
            id: 'UwDKu7VYtTw',
            title: 'Hạt Mưa Vương Vấn',
            artist: 'Đinh Hoàng Quốc',
            album: 'YouTube',
            durationMs: 273000,
            addedAtMs: 1700000000000,
            audioRelPath: 'hat_mua.UwDKu7VYtTw.m4a',
          ),
          BackupSongRecord(
            id: 'local_1',
            title: 'Bài máy',
            artist: 'Unknown',
            album: 'Local',
            durationMs: 180000,
            addedAtMs: 1700000000000,
            originalFilePath: '/storage/local_1.mp3',
          ),
        ],
        playlists: [
          BackupPlaylistRecord(
            id: 'pl1',
            name: 'Chill',
            songIds: ['UwDKu7VYtTw'],
            createdAtMs: 1700000000000,
          ),
        ],
        lyrics: {
          'UwDKu7VYtTw': LyricsEntry(
            raw: '[00:10.00] Câu 1',
            offsetMs: -500,
            useSynced: true,
            source: 'tap_sync',
          ),
        },
        aiSettings: AiSettings(apiKey: 'SECRET_KEY', model: 'gemini-2.5-flash'),
      );

  test('BackupManifest round-trip và mặc định KHÔNG xuất API Key', () {
    final m = sampleManifest();
    final jsonDefault = m.toJson();
    final restored = BackupManifest.fromJson(jsonDefault);

    expect(restored.songs.length, 2);
    expect(restored.playlists.length, 1);
    expect(restored.lyrics['UwDKu7VYtTw']?.offsetMs, -500);
    expect(restored.aiSettings?.apiKey, isEmpty);

    final jsonWithKey = m.toJson(includeApiKey: true);
    expect(BackupManifest.fromJson(jsonWithKey).aiSettings?.apiKey, 'SECRET_KEY');
  });

  test('buildRestorePlan chế độ Merge bỏ qua bài đã có và phát hiện bài YouTube thiếu file', () {
    final plan = buildRestorePlan(
      manifest: sampleManifest(),
      mode: RestoreMode.merge,
      existingSongIds: {'local_1'},
      existingPlaylistIds: const {},
      existingLyricIds: const {},
      resolveAudioPath: (r) => '/new/music/${r.audioRelPath ?? r.id}',
      resolveArtworkPath: (_) => null,
      fileExists: (_) => false,
    );

    expect(plan.songsToPut.map((s) => s.id).toList(), ['UwDKu7VYtTw']);
    expect(plan.playlistsToPut.length, 1);
    expect(plan.lyricsToPut.length, 1);
    expect(plan.missingYoutubeSongs.map((s) => s.id).toList(), ['UwDKu7VYtTw']);
  });

  test('buildRestorePlan chế độ Replace khôi phục toàn bộ kể cả ID đã tồn tại', () {
    final plan = buildRestorePlan(
      manifest: sampleManifest(),
      mode: RestoreMode.replace,
      existingSongIds: {'local_1', 'UwDKu7VYtTw'},
      existingPlaylistIds: {'pl1'},
      existingLyricIds: {'UwDKu7VYtTw'},
      resolveAudioPath: (r) => '/new/music/${r.audioRelPath ?? r.id}',
      resolveArtworkPath: (_) => null,
      fileExists: (_) => true,
    );

    expect(plan.songsToPut.length, 2);
    expect(plan.playlistsToPut.length, 1);
    expect(plan.lyricsToPut.length, 1);
    expect(plan.missingYoutubeSongs, isEmpty);
  });

  test('BackupSongRecord ghi/đọc isFavorite, playCount, lastPlayedAtMs và đưa vào Song khi khôi phục', () {
    const m = BackupManifest(
      createdAtMs: 1700000000000,
      includesMedia: false,
      songs: [
        BackupSongRecord(
          id: 'x',
          title: 'X',
          artist: 'A',
          album: 'B',
          durationMs: 1000,
          addedAtMs: 1700000000000,
          isFavorite: true,
          playCount: 4,
          lastPlayedAtMs: 1710000000000,
        ),
      ],
      playlists: [],
      lyrics: {},
    );
    final r = BackupManifest.fromJson(m.toJson()).songs.single;
    expect(r.isFavorite, true);
    expect(r.playCount, 4);
    expect(r.lastPlayedAtMs, 1710000000000);

    final plan = buildRestorePlan(
      manifest: m,
      mode: RestoreMode.replace,
      existingSongIds: const {},
      existingPlaylistIds: const {},
      existingLyricIds: const {},
      resolveAudioPath: (_) => '/x.mp3',
      resolveArtworkPath: (_) => null,
      fileExists: (_) => true,
    );
    final s = plan.songsToPut.single;
    expect(s.isFavorite, true);
    expect(s.playCount, 4);
    expect(s.lastPlayedAt, DateTime.fromMillisecondsSinceEpoch(1710000000000));
  });

  test('bản sao lưu cũ (không có field v3) vẫn khôi phục, mặc định 0/false/null', () {
    final old = {
      'version': 1,
      'createdAtMs': 1700000000000,
      'includesMedia': false,
      'songs': [
        {
          'id': 'old',
          'title': 'Cũ',
          'artist': 'A',
          'album': 'B',
          'durationMs': 1000,
          'addedAtMs': 1700000000000,
          'originalFilePath': '/old.mp3',
        },
      ],
      'playlists': [],
      'lyrics': {},
    };
    final r = BackupManifest.fromJson(old).songs.single;
    expect(r.isFavorite, false);
    expect(r.playCount, 0);
    expect(r.lastPlayedAtMs, isNull);
    // Không ghi field rỗng ra JSON để file không phình.
    expect(r.toJson().containsKey('playCount'), false);
  });
}
