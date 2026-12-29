import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/features/lyrics/domain/lyrics_data.dart';
import 'package:music_player/features/sync/domain/sync_models.dart';
import 'package:music_player/pc_server/pc_library_store.dart';
import 'package:music_player/pc_server/pc_music_server.dart';
import 'package:path/path.dart' as p;

void main() {
  group('PcLibraryStore', () {
    late Directory tempRoot;
    late Directory baseDir;
    late PcLibraryStore store;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('pc_store_test_');
      baseDir = Directory(p.join(tempRoot.path, 'MusicPlayer'));
      store = PcLibraryStore(
        baseDir,
        clock: () => DateTime.fromMillisecondsSinceEpoch(1700000000000),
      );
      await store.load();
    });

    tearDown(() async {
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('tạo thư mục mặc định và lưu/tải JSON atomic', () async {
      expect(await store.baseDir.exists(), isTrue);
      expect(await store.syncedDir.exists(), isTrue);
      expect(await store.artworksDir.exists(), isTrue);

      final pl = await store.createPlaylist('Nhạc Chill');
      expect(pl.name, 'Nhạc Chill');
      expect(await store.libraryFile.exists(), isTrue);
      expect(await File('${store.libraryFile.path}.tmp').exists(), isFalse);

      final reloaded = PcLibraryStore(baseDir);
      await reloaded.load();
      expect(reloaded.playlists.length, 1);
      expect(reloaded.playlists.first.name, 'Nhạc Chill');
    });

    test('scanDirectory quét đệ quy file nhạc hợp lệ và chống trùng', () async {
      final scanDir = Directory(p.join(tempRoot.path, 'ExternalMusic'));
      final subDir = Directory(p.join(scanDir.path, 'Sub'));
      await subDir.create(recursive: true);

      await File(p.join(scanDir.path, 'Sơn Tùng M-TP - Lạc Trôi.mp3'))
          .writeAsBytes([1, 2, 3, 4]);
      await File(p.join(subDir.path, 'Ballad Demo.flac'))
          .writeAsBytes([5, 6, 7]);
      await File(p.join(scanDir.path, 'notes.txt')).writeAsString('ignore');
      await File(p.join(scanDir.path, 'cover.jpg')).writeAsBytes([9, 9]);

      final firstCount = await store.scanDirectory(scanDir.path);
      expect(firstCount, 2);
      expect(store.songs.length, 2);

      final lacTroi = store.songs.firstWhere((s) => s.title == 'Lạc Trôi');
      expect(lacTroi.artist, 'Sơn Tùng M-TP');

      final ballad = store.songs.firstWhere((s) => s.title == 'Ballad Demo');
      expect(ballad.artist, 'Unknown');

      final secondCount = await store.scanDirectory(scanDir.path);
      expect(secondCount, 0);
      expect(store.songs.length, 2);
    });

    test('toggleFavorite, recordPlay và removeSong bảo vệ file ngoài baseDir',
        () async {
      final outsideFile = File(p.join(tempRoot.path, 'outside_song.mp3'));
      await outsideFile.writeAsBytes([10, 20, 30]);

      final insidePath = await store.prepareSyncedAudioPath('s_in', 'in.mp3');
      final insideFile = File(insidePath);
      await insideFile.writeAsBytes([40, 50, 60]);

      await store.addOrUpdateSong(PcSong(
        id: 's_out',
        title: 'Outside',
        artist: 'A',
        album: 'B',
        durationMs: 1000,
        filePath: outsideFile.path,
        addedAtMs: 1000,
      ));
      await store.addOrUpdateSong(PcSong(
        id: 's_in',
        title: 'Inside',
        artist: 'A',
        album: 'B',
        durationMs: 1000,
        filePath: insideFile.path,
        addedAtMs: 1000,
      ));

      final fav = await store.toggleFavorite('s_in');
      expect(fav?.isFavorite, isTrue);

      final played = await store.recordPlay('s_in');
      expect(played?.playCount, 1);
      expect(played?.lastPlayedAtMs, 1700000000000);

      // Xoá bài ngoài baseDir với deleteFile=true: chỉ gỡ khỏi thư viện, KHÔNG xoá file gốc!
      expect(await store.removeSong('s_out', deleteFile: true), isTrue);
      expect(await outsideFile.exists(), isTrue);

      // Xoá bài nằm trong baseDir với deleteFile=true: xoá cả file trong synced/.
      expect(await store.removeSong('s_in', deleteFile: true), isTrue);
      expect(await insideFile.exists(), isFalse);
    });

    test('prepareSyncedAudioPath và prepareArtworkPath chống path traversal',
        () async {
      final audioPath = await store.prepareSyncedAudioPath(
        '../../evil',
        '../../secret/../../track.mp3',
      );
      expect(
        PcLibraryStore.isWithinDirectory(audioPath, store.syncedDir.path),
        isTrue,
      );
      expect(p.basename(audioPath), 'track.mp3');

      final artPath = await store.prepareArtworkPath('..\\..\\bad\\id');
      expect(
        PcLibraryStore.isWithinDirectory(artPath, store.artworksDir.path),
        isTrue,
      );
    });

    test('playlist CRUD, lyrics và applyRemoteMerge tương thích Android',
        () async {
      final songPath = await store.prepareSyncedAudioPath('s1', 'song1.mp3');
      await File(songPath).writeAsBytes([1, 2, 3, 4, 5]);
      await store.addOrUpdateSong(PcSong(
        id: 's1',
        title: 'Bài 1',
        artist: 'Ca sĩ 1',
        album: 'Album',
        durationMs: 120000,
        filePath: songPath,
        addedAtMs: 1000,
        isFavorite: false,
        playCount: 2,
      ));

      final pl = await store.createPlaylist('Danh sách 1');
      expect(await store.addSongToPlaylist(pl.id, 's1'), isTrue);
      expect(store.getPlaylist(pl.id)?.songIds, ['s1']);

      await store.saveLyrics(
        's1',
        const LyricsEntry(raw: '[00:01.00] Alo', updatedAtMs: 500),
      );
      expect(store.getLyrics('s1')?.raw, '[00:01.00] Alo');

      final manifest = await store.buildManifest('PC-Test');
      expect(manifest.deviceName, 'PC-Test');
      expect(manifest.platform, 'windows');
      expect(manifest.songs.single.hasAudioFile, isTrue);
      expect(manifest.songs.single.fileSize, 5);
      expect(manifest.playlists.single.songIds, ['s1']);
      expect(manifest.lyrics['s1']?.raw, '[00:01.00] Alo');

      final newSongPath = await store.prepareSyncedAudioPath('s2', 'song2.mp3');
      await File(newSongPath).writeAsBytes([7, 8, 9]);

      final mergeResult = await store.applyRemoteMerge(
        {
          'songsToAdd': [
            const SyncSongItem(
              id: 's2',
              title: 'Bài 2',
              artist: 'Ca sĩ 2',
              album: 'Mobile',
              durationMs: 90000,
              addedAtMs: 2000,
              fileName: 'song2.mp3',
              fileSize: 3,
              isFavorite: true,
              playCount: 4,
              hasAudioFile: true,
            ).toJson(),
          ],
          'songUpdates': [
            const SyncSongMetadataUpdate(
              songId: 's1',
              isFavorite: true,
              playCount: 10,
              lastPlayedAtMs: 9999,
            ).toJson(),
          ],
          'playlists': [
            SyncPlaylistItem(
              id: pl.id,
              name: pl.name,
              songIds: const ['s1', 's2', 's1'],
              createdAtMs: pl.createdAtMs,
            ).toJson(),
          ],
          'lyrics': {
            's2': const LyricsEntry(
              raw: '[00:02.00] Xin chào',
              updatedAtMs: 3000,
            ).toMap(),
          },
        },
        uploadedAudioPaths: {'s2': newSongPath},
      );

      expect(mergeResult.addedSongs, 1);
      expect(mergeResult.updatedSongs, 1);
      expect(mergeResult.mergedPlaylists, 1);
      expect(mergeResult.savedLyrics, 1);

      expect(store.getSong('s1')?.isFavorite, isTrue);
      expect(store.getSong('s1')?.playCount, 10);
      expect(store.getSong('s2')?.filePath, newSongPath);
      expect(store.getPlaylist(pl.id)?.songIds, ['s1', 's2']);
      expect(store.getLyrics('s2')?.raw, '[00:02.00] Xin chào');

      expect(await store.removeSongFromPlaylist(pl.id, 's2'), isTrue);
      expect(store.getPlaylist(pl.id)?.songIds, ['s1']);
      expect(await store.deletePlaylist(pl.id), isTrue);
      expect(store.playlists, isEmpty);
    });
  });

  group('PcMusicServer HTTP & Range', () {
    late Directory tempRoot;
    late PcLibraryStore store;
    late PcMusicServer server;
    late HttpClient client;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('pc_server_test_');
      store = PcLibraryStore(Directory(p.join(tempRoot.path, 'MusicPlayer')));
      await store.load();
      server = PcMusicServer(
        store: store,
        deviceName: 'Test-PC',
        localIpsProvider: () async => ['192.168.1.50'],
      );
      await server.start(
        preferredPort: 0,
        customPin: '123456',
        enableUdpDiscovery: false,
      );
      client = HttpClient();
    });

    tearDown(() async {
      client.close(force: true);
      await server.stop();
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    Future<({int status, String body, HttpHeaders headers})> request(
      String method,
      String path, {
      Map<String, String>? headers,
      Object? body,
    }) async {
      final req = await client.open(
        method,
        '127.0.0.1',
        server.port,
        path,
      );
      headers?.forEach((k, v) => req.headers.set(k, v));
      if (body is List<int>) {
        req.add(body);
      } else if (body is String) {
        req.write(body);
      } else if (body != null) {
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode(body));
      }
      final res = await req.close();
      final bytes = await res.fold<List<int>>(<int>[], (a, b) => a..addAll(b));
      return (
        status: res.statusCode,
        body: utf8.decode(bytes, allowMalformed: true),
        headers: res.headers,
      );
    }

    test('GET /api/ping không cần PIN, /api/manifest bắt buộc PIN', () async {
      final ping = await request('GET', '/api/ping');
      expect(ping.status, HttpStatus.ok);
      final pingJson = jsonDecode(ping.body) as Map<String, dynamic>;
      expect(pingJson['app'], 'music_player');
      expect(pingJson['platform'], 'windows');
      expect(pingJson['deviceName'], 'Test-PC');
      expect(pingJson['port'], server.port);

      final unauth = await request('GET', '/api/manifest');
      expect(unauth.status, HttpStatus.unauthorized);

      final wrongPin = await request(
        'GET',
        '/api/manifest',
        headers: {'X-Sync-Pin': '000000'},
      );
      expect(wrongPin.status, HttpStatus.unauthorized);

      final ok = await request(
        'GET',
        '/api/manifest',
        headers: {'X-Sync-Pin': '123456'},
      );
      expect(ok.status, HttpStatus.ok);
      final manifest = SyncManifest.fromJson(jsonDecode(ok.body));
      expect(manifest.deviceName, 'Test-PC');
    });

    test('Upload audio/artwork, merge và stream Range 206 Partial Content',
        () async {
      final bytes = List<int>.generate(16, (i) => i + 65); // 'ABCDEFGHIJKLMNOP'
      final upAudio = await request(
        'POST',
        '/api/audio/song_x',
        headers: {
          'X-Sync-Pin': '123456',
          'X-File-Name': Uri.encodeComponent('Nhạc Test.mp3'),
        },
        body: bytes,
      );
      expect(upAudio.status, HttpStatus.ok);
      final upJson = jsonDecode(upAudio.body) as Map<String, dynamic>;
      expect(upJson['ok'], isTrue);
      expect(upJson['path'], isNotEmpty);

      final upArt = await request(
        'POST',
        '/api/artwork/song_x',
        headers: {'X-Sync-Pin': '123456'},
        body: [0xFF, 0xD8, 0xFF],
      );
      expect(upArt.status, HttpStatus.ok);

      final merge = await request(
        'POST',
        '/api/merge',
        headers: {'X-Sync-Pin': '123456'},
        body: {
          'songsToAdd': [
            const SyncSongItem(
              id: 'song_x',
              title: 'Nhạc Test',
              artist: 'Test Artist',
              album: 'Test Album',
              durationMs: 10000,
              addedAtMs: 12345,
              fileName: 'Nhạc Test.mp3',
              fileSize: 16,
              hasAudioFile: true,
              hasArtwork: true,
            ).toJson(),
          ],
          'songUpdates': const <Object>[],
          'playlists': const <Object>[],
          'lyrics': {
            'song_x': const LyricsEntry(raw: '[00:00.50] Hello').toMap(),
          },
        },
      );
      expect(merge.status, HttpStatus.ok);
      expect(store.getSong('song_x')?.title, 'Nhạc Test');

      // Kiểm tra Range 206 trên /api/audio/song_x
      final apiRange = await request(
        'GET',
        '/api/audio/song_x',
        headers: {
          'X-Sync-Pin': '123456',
          'Range': 'bytes=2-5',
        },
      );
      expect(apiRange.status, HttpStatus.partialContent);
      expect(apiRange.headers.value('content-range'), 'bytes 2-5/16');
      expect(apiRange.headers.value('x-file-name'), isNotNull);
      expect(apiRange.body, 'CDEF');

      // Kiểm tra Range 206 trên /local/audio/song_x
      final localRange = await request(
        'GET',
        '/local/audio/song_x',
        headers: {'Range': 'bytes=10-'},
      );
      expect(localRange.status, HttpStatus.partialContent);
      expect(localRange.headers.value('content-range'), 'bytes 10-15/16');
      expect(localRange.body, 'KLMNOP');

      // Range sai -> 416
      final badRange = await request(
        'GET',
        '/local/audio/song_x',
        headers: {'Range': 'bytes=999-1000'},
      );
      expect(badRange.status, HttpStatus.requestedRangeNotSatisfiable);

      // Artwork
      final artRes = await request('GET', '/api/artwork/song_x',
          headers: {'X-Sync-Pin': '123456'});
      expect(artRes.status, HttpStatus.ok);
    });

    test('Localhost Web UI, state, scan, favorite, play, playlist, lyrics, PIN',
        () async {
      final html = await request('GET', '/');
      expect(html.status, HttpStatus.ok);
      expect(html.body, contains('Music Player'));
      expect(html.body, contains('Đồng bộ PC ↔ Mobile'));

      final scanDir = Directory(p.join(tempRoot.path, 'ScanFolder'));
      await scanDir.create();
      await File(p.join(scanDir.path, 'Đen - Mang Tiền Về Cho Mẹ.mp3'))
          .writeAsBytes([1, 2, 3]);

      final scanRes = await request(
        'POST',
        '/local/scan',
        body: {'path': scanDir.path},
      );
      expect(scanRes.status, HttpStatus.ok);
      expect((jsonDecode(scanRes.body) as Map)['addedCount'], 1);

      final stateRes = await request('GET', '/local/state');
      expect(stateRes.status, HttpStatus.ok);
      final stateJson = jsonDecode(stateRes.body) as Map<String, dynamic>;
      expect(stateJson['pin'], '123456');
      expect(stateJson['ips'], ['192.168.1.50']);
      final songs = stateJson['songs'] as List;
      expect(songs.length, 1);
      final songId = (songs.first as Map)['id'] as String;

      final favRes = await request('POST', '/local/favorite/$songId');
      expect(favRes.status, HttpStatus.ok);
      expect((jsonDecode(favRes.body) as Map)['isFavorite'], isTrue);

      final playRes = await request('POST', '/local/play/$songId');
      expect(playRes.status, HttpStatus.ok);
      expect((jsonDecode(playRes.body) as Map)['playCount'], 1);

      final createPl = await request(
        'POST',
        '/local/playlist',
        body: {'name': 'Playlist PC'},
      );
      expect(createPl.status, HttpStatus.ok);
      final plId = ((jsonDecode(createPl.body) as Map)['playlist'] as Map)['id']
          as String;

      final addPl = await request(
        'POST',
        '/local/playlist/$plId/songs',
        body: {'songId': songId},
      );
      expect(addPl.status, HttpStatus.ok);

      final saveLyrics = await request(
        'POST',
        '/local/lyrics/$songId',
        body: {'raw': '[00:05.00] Mang tiền về cho mẹ', 'offsetMs': 100},
      );
      expect(saveLyrics.status, HttpStatus.ok);

      final getLyrics = await request('GET', '/local/lyrics/$songId');
      expect(getLyrics.status, HttpStatus.ok);
      final lyricsJson = jsonDecode(getLyrics.body) as Map<String, dynamic>;
      expect(lyricsJson['found'], isTrue);
      expect((lyricsJson['lyrics'] as Map)['offsetMs'], 100);

      final regen = await request('POST', '/local/sync/regenerate-pin');
      expect(regen.status, HttpStatus.ok);
      final newPin = (jsonDecode(regen.body) as Map)['pin'] as String;
      expect(newPin.length, 6);
      expect(server.pin, newPin);

      final rmFromPl =
          await request('DELETE', '/local/playlist/$plId/songs/$songId');
      expect(rmFromPl.status, HttpStatus.ok);

      final delPl = await request('DELETE', '/local/playlist/$plId');
      expect(delPl.status, HttpStatus.ok);

      final delSong = await request('DELETE', '/local/song/$songId');
      expect(delSong.status, HttpStatus.ok);
      expect(store.songs, isEmpty);
    });

    test('parseByteRange xử lý đủ các trường hợp biên', () {
      expect(
          PcMusicServer.parseByteRange('bytes=0-9', 100), (start: 0, end: 9));
      expect(
          PcMusicServer.parseByteRange('bytes=50-', 100), (start: 50, end: 99));
      expect(
          PcMusicServer.parseByteRange('bytes=-20', 100), (start: 80, end: 99));
      expect(PcMusicServer.parseByteRange('bytes=0-500', 100),
          (start: 0, end: 99));
      expect(PcMusicServer.parseByteRange('bytes=100-120', 100), isNull);
      expect(PcMusicServer.parseByteRange('bytes=20-10', 100), isNull);
    });
  });
}
