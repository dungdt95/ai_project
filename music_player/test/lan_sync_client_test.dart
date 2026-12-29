import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/core/storage/app_dirs.dart';
import 'package:music_player/features/lyrics/domain/lyrics_data.dart';
import 'package:music_player/features/sync/data/lan_sync_client.dart';
import 'package:music_player/features/sync/data/lan_sync_server.dart';
import 'package:music_player/features/sync/data/sync_local_store.dart';
import 'package:music_player/features/sync/domain/sync_models.dart';
import 'package:path/path.dart' as p;

class _FakeSyncLocalStore implements SyncLocalStore {
  _FakeSyncLocalStore(this.tempDir);

  final Directory tempDir;
  final List<SyncSongItem> songs = [];
  final Map<String, String> audioPaths = {};
  final Map<String, String> artworkPaths = {};
  final List<SyncPlaylistItem> playlists = [];
  final Map<String, LyricsEntry> lyrics = {};

  final List<SyncSongMetadataUpdate> appliedUpdates = [];
  bool serverMergeCalled = false;

  @override
  Future<SyncManifest> buildManifest() async => SyncManifest(
        deviceName: 'TestDevice',
        platform: 'windows',
        generatedAtMs: 1700000000000,
        songs: List.unmodifiable(songs),
        playlists: List.unmodifiable(playlists),
        lyrics: Map.unmodifiable(lyrics),
      );

  @override
  Future<String?> getAudioFilePath(String songId) async => audioPaths[songId];

  @override
  Future<String?> getArtworkFilePath(String songId) async =>
      artworkPaths[songId];

  @override
  Future<String> prepareDownloadedAudioPath(
    String fileName,
    String songId,
  ) async =>
      p.join(tempDir.path, sanitizeSyncFileName(fileName));

  @override
  Future<String> prepareDownloadedArtworkPath(String songId) async =>
      p.join(tempDir.path, '${sanitizeSyncFileName(songId)}.jpg');

  @override
  Future<void> saveDownloadedSong(
    SyncSongItem item,
    String audioPath,
    String? artworkPath,
  ) async {
    songs.add(item);
    audioPaths[item.id] = audioPath;
    if (artworkPath != null) artworkPaths[item.id] = artworkPath;
  }

  @override
  Future<void> applyLocalMerge({
    required List<SyncSongMetadataUpdate> songUpdates,
    required List<SyncPlaylistItem> playlists,
    required Map<String, LyricsEntry> lyrics,
  }) async {
    appliedUpdates.addAll(songUpdates);
    for (final pl in playlists) {
      this.playlists.removeWhere((e) => e.id == pl.id);
      this.playlists.add(pl);
    }
    this.lyrics.addAll(lyrics);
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
    serverMergeCalled = true;
    for (final s in songsToAdd) {
      await saveDownloadedSong(
        s,
        uploadedAudioPaths[s.id] ?? '',
        uploadedArtworkPaths[s.id],
      );
    }
    await applyLocalMerge(
      songUpdates: songUpdates,
      playlists: playlists,
      lyrics: lyrics,
    );
  }
}

typedef _AdapterHandler = Future<ResponseBody> Function(
  RequestOptions options,
  Stream<Uint8List>? requestStream,
);

class _FakeDioAdapter implements HttpClientAdapter {
  _FakeDioAdapter(this.handler);
  final _AdapterHandler handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options, requestStream);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(int status, Object body) => ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late Directory docsDir;
  late Directory supportDir;
  late _FakeSyncLocalStore store;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('music_sync_test_');
    docsDir = await Directory(p.join(tempDir.path, 'docs')).create();
    supportDir = await Directory(p.join(tempDir.path, 'support')).create();
    store = _FakeSyncLocalStore(tempDir);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async {
        switch (call.method) {
          case 'getApplicationDocumentsDirectory':
          case 'getExternalStorageDirectory':
            return docsDir.path;
          case 'getApplicationSupportDirectory':
            return supportDir.path;
          default:
            return tempDir.path;
        }
      },
    );
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      null,
    );
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('LanSyncClient error mapping', () {
    test('trả thông báo Sai mã PIN khi server trả 401', () async {
      final dio = Dio();
      dio.httpClientAdapter = _FakeDioAdapter(
        (_, __) async => _jsonResponse(401, {'error': 'Unauthorized'}),
      );
      final client = LanSyncClient(dio: dio, store: store);

      expect(
        () => client.fetchRemoteManifest(
          host: '192.168.1.5',
          port: 45890,
          pin: '000000',
        ),
        throwsA(
          isA<SyncException>().having(
            (e) => e.message,
            'message',
            contains('Sai mã PIN'),
          ),
        ),
      );
    });

    test('trả thông báo thân thiện khi timeout hoặc mất kết nối', () async {
      final dio = Dio();
      dio.httpClientAdapter = _FakeDioAdapter((options, __) async {
        throw DioException.connectionTimeout(
          timeout: const Duration(seconds: 8),
          requestOptions: options,
        );
      });
      final client = LanSyncClient(dio: dio, store: store);

      expect(
        () => client.fetchRemoteManifest(
          host: '192.168.1.99',
          port: 45890,
          pin: '123456',
        ),
        throwsA(
          isA<SyncException>().having(
            (e) => e.message,
            'message',
            contains('Quá thời gian kết nối'),
          ),
        ),
      );
    });

    test('trả SyncException khi JSON manifest bị hỏng', () async {
      final dio = Dio();
      dio.httpClientAdapter = _FakeDioAdapter(
        (_, __) async => ResponseBody.fromString('not-json', 200),
      );
      final client = LanSyncClient(dio: dio, store: store);

      expect(
        () => client.fetchRemoteManifest(
          host: '192.168.1.5',
          port: 45890,
          pin: '123456',
        ),
        throwsA(isA<SyncException>()),
      );
    });
  });

  group('LanSyncClient executeSync', () {
    test('lỗi 1 bài không dừng cả lô và vẫn merge thành công', () async {
      final localAudio = File(p.join(tempDir.path, 'local.mp3'));
      await localAudio.writeAsBytes([1, 2, 3, 4]);
      store.songs.add(const SyncSongItem(
        id: 'local_1',
        title: 'Local Song',
        artist: 'Artist',
        album: 'Album',
        durationMs: 120000,
        addedAtMs: 1700000000000,
        fileName: 'local.mp3',
        fileSize: 4,
        hasAudioFile: true,
      ));
      store.audioPaths['local_1'] = localAudio.path;

      Map<String, dynamic>? mergedPayload;
      final dio = Dio();
      dio.httpClientAdapter = _FakeDioAdapter((options, stream) async {
        final path = options.uri.path;
        if (options.method == 'GET' && path == '/api/manifest') {
          return _jsonResponse(
            200,
            const SyncManifest(
              deviceName: 'Server',
              platform: 'android',
              generatedAtMs: 1700000000000,
              songs: [
                SyncSongItem(
                  id: 'ok_song',
                  title: 'Ok Song',
                  artist: 'A',
                  album: 'Al',
                  durationMs: 1000,
                  addedAtMs: 1000,
                  fileName: 'ok.mp3',
                  fileSize: 3,
                  hasAudioFile: true,
                ),
                SyncSongItem(
                  id: 'bad_song',
                  title: 'Bad Song',
                  artist: 'B',
                  album: 'Al',
                  durationMs: 1000,
                  addedAtMs: 1000,
                  fileName: 'bad.mp3',
                  fileSize: 3,
                  hasAudioFile: true,
                ),
              ],
              playlists: [
                SyncPlaylistItem(
                  id: 'pl_1',
                  name: 'Sync PL',
                  songIds: ['ok_song'],
                  createdAtMs: 100,
                ),
              ],
              lyrics: {
                'ok_song': LyricsEntry(raw: '[00:01.00] Hi'),
              },
            ).toJson(),
          );
        }
        if (options.method == 'GET' && path == '/api/audio/ok_song') {
          return ResponseBody.fromBytes(
            [10, 20, 30],
            200,
            headers: {
              'x-file-name': ['ok.mp3'],
            },
          );
        }
        if (options.method == 'GET' && path == '/api/audio/bad_song') {
          return _jsonResponse(500, {'error': 'Broken file'});
        }
        if (options.method == 'POST' && path == '/api/audio/local_1') {
          if (stream != null) await stream.drain<void>();
          return _jsonResponse(200, {'saved': true});
        }
        if (options.method == 'POST' && path == '/api/merge') {
          if (stream != null) {
            final bytes = await stream.fold<List<int>>(
              <int>[],
              (prev, chunk) => prev..addAll(chunk),
            );
            mergedPayload =
                jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
          }
          return _jsonResponse(200, {'ok': true});
        }
        return _jsonResponse(404, {'error': 'Not found'});
      });

      final client = LanSyncClient(dio: dio, store: store);
      final summary = await client.executeSync(
        host: '192.168.1.10',
        port: 45890,
        pin: '123456',
        direction: SyncDirection.twoWay,
      );

      expect(summary.cancelled, isFalse);
      expect(summary.downloadedSongs, 1);
      expect(summary.uploadedSongs, 1);
      expect(summary.syncedPlaylists, 1);
      expect(summary.syncedLyrics, 1);
      expect(summary.errors.length, 1);
      expect(summary.errors.first, contains('Bad Song'));
      expect(store.audioPaths['ok_song'], isNotNull);
      expect(
          await File(store.audioPaths['ok_song']!).readAsBytes(), [10, 20, 30]);
      expect(mergedPayload, isNotNull);
    });

    test('hỗ trợ huỷ đồng bộ giữa chừng bằng CancelToken', () async {
      final dio = Dio();
      final cancelToken = CancelToken();
      dio.httpClientAdapter = _FakeDioAdapter((options, __) async {
        if (options.uri.path == '/api/manifest') {
          cancelToken.cancel('user cancelled');
          return _jsonResponse(
            200,
            const SyncManifest(
              deviceName: 'Server',
              platform: 'android',
              generatedAtMs: 1,
              songs: [
                SyncSongItem(
                  id: 's1',
                  title: 'Song 1',
                  artist: 'A',
                  album: 'Al',
                  durationMs: 1000,
                  addedAtMs: 1000,
                  fileName: 's1.mp3',
                  fileSize: 3,
                  hasAudioFile: true,
                ),
              ],
              playlists: [],
              lyrics: {},
            ).toJson(),
          );
        }
        return _jsonResponse(200, {'ok': true});
      });

      final client = LanSyncClient(dio: dio, store: store);
      final summary = await client.executeSync(
        host: '192.168.1.10',
        port: 45890,
        pin: '123456',
        direction: SyncDirection.twoWay,
        cancelToken: cancelToken,
      );

      expect(summary.cancelled, isTrue);
      expect(summary.downloadedSongs, 0);
    });
  });

  group('LanSyncServer HTTP integration', () {
    HttpOverrides? savedOverrides;

    setUp(() {
      savedOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
    });

    tearDown(() {
      HttpOverrides.global = savedOverrides;
    });

    test(
        'ping không cần PIN, manifest yêu cầu đúng PIN và merge kích hoạt callback',
        () async {
      var changed = false;
      final serverStore = _FakeSyncLocalStore(tempDir);
      serverStore.songs.add(const SyncSongItem(
        id: 'srv_1',
        title: 'Server Song',
        artist: 'Artist',
        album: 'Album',
        durationMs: 1000,
        addedAtMs: 1000,
        fileName: 'srv.mp3',
        fileSize: 3,
        hasAudioFile: false,
      ));

      final server = LanSyncServer(
        store: serverStore,
        onDataChanged: () => changed = true,
      );
      await server.start(preferredPort: 0, customPin: '654321');
      addTearDown(server.stop);

      final dio = Dio();
      final ping = await dio.get<Map<String, dynamic>>(
        'http://127.0.0.1:${server.port}/api/ping',
      );
      expect(ping.data?['app'], 'music_player');
      expect(ping.data?['port'], server.port);

      final client = LanSyncClient(dio: dio, store: store);
      expect(
        () => client.fetchRemoteManifest(
          host: '127.0.0.1',
          port: server.port,
          pin: '000000',
        ),
        throwsA(
          isA<SyncException>().having(
            (e) => e.message,
            'message',
            contains('Sai mã PIN'),
          ),
        ),
      );

      final manifest = await client.fetchRemoteManifest(
        host: '127.0.0.1',
        port: server.port,
        pin: '654321',
      );
      expect(manifest.songs.map((s) => s.id), ['srv_1']);

      final mergeRes = await dio.post<Map<String, dynamic>>(
        'http://127.0.0.1:${server.port}/api/merge',
        data: {
          'songsToAdd': [],
          'songUpdates': [
            {
              'songId': 'srv_1',
              'isFavorite': true,
              'playCount': 3,
            }
          ],
          'playlists': [],
          'lyrics': {},
        },
        options: Options(headers: {'X-Sync-Pin': '654321'}),
      );
      expect(mergeRes.data?['ok'], isTrue);
      expect(serverStore.serverMergeCalled, isTrue);
      expect(changed, isTrue);
      expect(serverStore.appliedUpdates.length, 1);
      expect(serverStore.appliedUpdates.first.songId, 'srv_1');
      expect(serverStore.appliedUpdates.first.isFavorite, isTrue);
      expect(serverStore.appliedUpdates.first.playCount, 3);
    });

    test(
        'từ chối 401 khi thiếu hoặc sai X-Sync-Pin cho manifest, audio, artwork và merge',
        () async {
      final serverStore = _FakeSyncLocalStore(tempDir);
      final server = LanSyncServer(store: serverStore);
      await server.start(preferredPort: 0, customPin: '135790');
      addTearDown(server.stop);

      final dio = Dio(BaseOptions(validateStatus: (_) => true));
      final baseUrl = 'http://127.0.0.1:${server.port}';

      // /api/ping luôn cho phép không cần PIN
      final pingRes = await dio.get<Map<String, dynamic>>('$baseUrl/api/ping');
      expect(pingRes.statusCode, 200);

      for (final headers in <Map<String, String>>[
        {},
        {'X-Sync-Pin': '999999'},
      ]) {
        final opts = Options(headers: headers);

        final rManifest =
            await dio.get<Object?>('$baseUrl/api/manifest', options: opts);
        expect(rManifest.statusCode, 401);

        final rGetAudio =
            await dio.get<Object?>('$baseUrl/api/audio/s1', options: opts);
        expect(rGetAudio.statusCode, 401);

        final rPostAudio = await dio.post<Object?>(
          '$baseUrl/api/audio/s1',
          data: [1, 2, 3],
          options: opts,
        );
        expect(rPostAudio.statusCode, 401);

        final rGetArt =
            await dio.get<Object?>('$baseUrl/api/artwork/s1', options: opts);
        expect(rGetArt.statusCode, 401);

        final rPostArt = await dio.post<Object?>(
          '$baseUrl/api/artwork/s1',
          data: [4, 5, 6],
          options: opts,
        );
        expect(rPostArt.statusCode, 401);

        final rMerge = await dio.post<Object?>(
          '$baseUrl/api/merge',
          data: {
            'songsToAdd': [],
            'songUpdates': [],
            'playlists': [],
            'lyrics': {}
          },
          options: opts,
        );
        expect(rMerge.statusCode, 401);
      }
    });

    test(
        'upload audio + artwork có path traversal (../../evil.mp3) được sanitize an toàn trong thư mục app và merge cập nhật store',
        () async {
      var dataChangedCount = 0;
      final serverStore = _FakeSyncLocalStore(tempDir);
      final server = LanSyncServer(
        store: serverStore,
        onDataChanged: () => dataChangedCount++,
      );
      await server.start(preferredPort: 0, customPin: '246810');
      addTearDown(server.stop);

      final dio = Dio(BaseOptions(validateStatus: (_) => true));
      final baseUrl = 'http://127.0.0.1:${server.port}';
      final authHeaders = {'X-Sync-Pin': '246810'};

      // Upload audio với X-File-Name chứa path traversal (URL-encoded & thô)
      final audioBytes = [11, 22, 33, 44, 55];
      final uploadAudioRes = await dio.post<Map<String, dynamic>>(
        '$baseUrl/api/audio/song_evil',
        data: Stream.fromIterable([audioBytes]),
        options: Options(
          headers: {
            ...authHeaders,
            Headers.contentLengthHeader: audioBytes.length,
            'Content-Type': 'application/octet-stream',
            'X-File-Name': Uri.encodeComponent('../../evil.mp3'),
          },
        ),
      );
      expect(uploadAudioRes.statusCode, 200);
      expect(uploadAudioRes.data?['saved'], isTrue);
      expect(uploadAudioRes.data?['fileName'], 'evil.mp3');

      // Upload artwork với songId chứa path traversal
      final artBytes = [0xFF, 0xD8, 0xFF, 0xD9];
      final encodedEvilId = Uri.encodeComponent('../../evil_art');
      final uploadArtRes = await dio.post<Map<String, dynamic>>(
        '$baseUrl/api/artwork/$encodedEvilId',
        data: Stream.fromIterable([artBytes]),
        options: Options(
          headers: {
            ...authHeaders,
            Headers.contentLengthHeader: artBytes.length,
            'Content-Type': 'image/jpeg',
          },
        ),
      );
      expect(uploadArtRes.statusCode, 200);
      expect(uploadArtRes.data?['saved'], isTrue);

      // Upload thêm artwork khớp song_evil để test POST /api/merge gắn đúng file
      final uploadArtForSong = await dio.post<Map<String, dynamic>>(
        '$baseUrl/api/artwork/song_evil',
        data: Stream.fromIterable([artBytes]),
        options: Options(
          headers: {
            ...authHeaders,
            Headers.contentLengthHeader: artBytes.length,
            'Content-Type': 'image/jpeg',
          },
        ),
      );
      expect(uploadArtForSong.statusCode, 200);

      // Đảm bảo không có file nào bị ghi ra ngoài docsDir / supportDir
      expect(File(p.join(tempDir.path, 'evil.mp3')).existsSync(), isFalse);
      expect(File(p.join(tempDir.path, 'evil_art.jpg')).existsSync(), isFalse);

      // POST /api/merge kích hoạt onDataChanged và cập nhật bài hát, playlist, lyrics trong store
      final mergeRes = await dio.post<Map<String, dynamic>>(
        '$baseUrl/api/merge',
        data: {
          'songsToAdd': [
            const SyncSongItem(
              id: 'song_evil',
              title: 'Bài Hát An Toàn',
              artist: 'Ca Sĩ',
              album: 'Album',
              durationMs: 120000,
              addedAtMs: 1710000000000,
              fileName: '../../evil.mp3',
              fileSize: 5,
              hasAudioFile: true,
              hasArtwork: true,
            ).toJson(),
          ],
          'songUpdates': [],
          'playlists': [
            const SyncPlaylistItem(
              id: 'pl_merged',
              name: 'Playlist Đồng Bộ',
              songIds: ['song_evil'],
              createdAtMs: 1710000000000,
            ).toJson(),
          ],
          'lyrics': {
            'song_evil': const LyricsEntry(
              raw: '[00:01.00] Lời bài hát',
              updatedAtMs: 1710000000500,
            ).toMap(),
          },
        },
        options: Options(headers: authHeaders),
      );
      expect(mergeRes.statusCode, 200);
      expect(mergeRes.data?['ok'], isTrue);
      expect(dataChangedCount, 1);

      expect(serverStore.songs.map((s) => s.id), contains('song_evil'));
      final savedAudio = serverStore.audioPaths['song_evil']!;
      final savedArt = serverStore.artworkPaths['song_evil']!;
      final expectedSyncedDir = await AppDirs.syncedDir();
      final expectedArtDir = await AppDirs.artworkDir();
      expect(isAppOwnedFile(savedAudio, expectedSyncedDir.path), isTrue);
      expect(isAppOwnedFile(savedArt, expectedArtDir.path), isTrue);
      expect(p.basename(savedAudio), 'evil.mp3');
      expect(await File(savedAudio).readAsBytes(), audioBytes);
      expect(await File(savedArt).readAsBytes(), artBytes);
      expect(serverStore.playlists.map((pl) => pl.id), ['pl_merged']);
      expect(serverStore.lyrics['song_evil']?.raw, '[00:01.00] Lời bài hát');
    });

    test('POST /api/merge trả 400 với JSON hỏng và không gọi onDataChanged',
        () async {
      var changed = false;
      final serverStore = _FakeSyncLocalStore(tempDir);
      final server = LanSyncServer(
        store: serverStore,
        onDataChanged: () => changed = true,
      );
      await server.start(preferredPort: 0, customPin: '111222');
      addTearDown(server.stop);

      final dio = Dio(BaseOptions(validateStatus: (_) => true));
      final baseUrl = 'http://127.0.0.1:${server.port}';

      final badJson = await dio.post<Map<String, dynamic>>(
        '$baseUrl/api/merge',
        data: '{not-valid-json',
        options: Options(
          headers: {'X-Sync-Pin': '111222', 'Content-Type': 'application/json'},
        ),
      );
      expect(badJson.statusCode, 400);
      expect(changed, isFalse);

      final nonObject = await dio.post<Map<String, dynamic>>(
        '$baseUrl/api/merge',
        data: '[1, 2, 3]',
        options: Options(
          headers: {'X-Sync-Pin': '111222', 'Content-Type': 'application/json'},
        ),
      );
      expect(nonObject.statusCode, 400);
      expect(changed, isFalse);
    });

    test(
        'GET audio/artwork trả 404 khi thiếu file và regeneratePin vô hiệu PIN cũ',
        () async {
      final serverStore = _FakeSyncLocalStore(tempDir);
      final server = LanSyncServer(store: serverStore);
      await server.start(preferredPort: 0, customPin: '123456');
      addTearDown(server.stop);

      final dio = Dio(BaseOptions(validateStatus: (_) => true));
      final baseUrl = 'http://127.0.0.1:${server.port}';

      final missingAudio = await dio.get<Object?>(
        '$baseUrl/api/audio/unknown',
        options: Options(headers: {'X-Sync-Pin': '123456'}),
      );
      expect(missingAudio.statusCode, 404);

      final missingArt = await dio.get<Object?>(
        '$baseUrl/api/artwork/unknown',
        options: Options(headers: {'X-Sync-Pin': '123456'}),
      );
      expect(missingArt.statusCode, 404);

      server.regeneratePin();
      expect(server.pin, isNot('123456'));

      final oldPinRes = await dio.get<Object?>(
        '$baseUrl/api/manifest',
        options: Options(headers: {'X-Sync-Pin': '123456'}),
      );
      expect(oldPinRes.statusCode, 401);

      final newPinRes = await dio.get<Object?>(
        '$baseUrl/api/manifest',
        options: Options(headers: {'X-Sync-Pin': server.pin}),
      );
      expect(newPinRes.statusCode, 200);
    });
  });
}
