import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/features/lyrics/domain/lyrics_data.dart';
import 'package:music_player/features/sync/domain/sync_models.dart';

SyncSongItem _song({
  required String id,
  required String title,
  String artist = 'Ca sĩ',
  bool hasAudio = true,
  bool hasArtwork = false,
  bool isFavorite = false,
  int playCount = 0,
  int? lastPlayedAtMs,
}) =>
    SyncSongItem(
      id: id,
      title: title,
      artist: artist,
      album: 'Album',
      durationMs: 180000,
      addedAtMs: 1700000000000,
      fileName: '$id.mp3',
      fileSize: 1024,
      isFavorite: isFavorite,
      playCount: playCount,
      lastPlayedAtMs: lastPlayedAtMs,
      hasAudioFile: hasAudio,
      hasArtwork: hasArtwork,
    );

SyncManifest _manifest({
  List<SyncSongItem> songs = const [],
  List<SyncPlaylistItem> playlists = const [],
  Map<String, LyricsEntry> lyrics = const {},
}) =>
    SyncManifest(
      deviceName: 'Device',
      platform: 'windows',
      generatedAtMs: 1700000000000,
      songs: songs,
      playlists: playlists,
      lyrics: lyrics,
    );

void main() {
  group('Sync models JSON safety', () {
    test('round-trip SyncManifest đầy đủ và kiểm kiểu an toàn', () {
      final manifest = SyncManifest(
        deviceName: 'PC-Home',
        platform: 'windows',
        generatedAtMs: 1710000000000,
        songs: [
          _song(
            id: 's1',
            title: 'Lạc Trôi',
            artist: 'Sơn Tùng',
            isFavorite: true,
            playCount: 5,
            lastPlayedAtMs: 1710000000123,
            hasArtwork: true,
          ),
        ],
        playlists: const [
          SyncPlaylistItem(
            id: 'p1',
            name: 'Chill',
            songIds: ['s1'],
            createdAtMs: 1710000000000,
          ),
        ],
        lyrics: const {
          's1': LyricsEntry(
            raw: '[00:01.00] Hello',
            offsetMs: 100,
            useSynced: true,
            source: 'lrclib',
            updatedAtMs: 1710000000999,
          ),
        },
      );

      final parsed = SyncManifest.fromJson(manifest.toJson());
      expect(parsed.deviceName, 'PC-Home');
      expect(parsed.songs.length, 1);
      expect(parsed.songs.first.isFavorite, isTrue);
      expect(parsed.songs.first.playCount, 5);
      expect(parsed.playlists.first.songIds, ['s1']);
      expect(parsed.lyrics['s1']?.updatedAtMs, 1710000000999);
    });

    test('JSON hỏng hoặc sai kiểu ném FormatException / bỏ qua phần tử lỗi',
        () {
      expect(() => SyncManifest.fromJson('not-a-map'), throwsFormatException);
      expect(() => SyncManifest.fromJson({'version': 'abc'}),
          throwsFormatException);

      final partial = SyncManifest.fromJson({
        'version': 1,
        'songs': [
          {'id': 123, 'title': 'bad'},
          {'id': 'ok', 'title': 'Good', 'playCount': -5},
        ],
        'playlists': [
          {'id': '', 'name': 'bad'},
          {
            'id': 'p1',
            'name': 'Valid',
            'songIds': ['ok', 42]
          },
        ],
      });
      expect(partial.songs.length, 1);
      expect(partial.songs.first.playCount, 0);
      expect(partial.playlists.length, 1);
      expect(partial.playlists.first.songIds, ['ok']);
    });

    test('SyncDeviceInfo.fromJson dùng fallbackHost và từ chối port <= 0', () {
      final info = SyncDeviceInfo.fromJson(
        {'deviceName': 'Pixel', 'platform': 'android', 'port': 45890},
        fallbackHost: '192.168.1.20',
      );
      expect(info, isNotNull);
      expect(info!.host, '192.168.1.20');
      expect(
        SyncDeviceInfo.fromJson({'port': 0}, fallbackHost: '192.168.1.20'),
        isNull,
      );
    });
  });

  group('sanitizeSyncFileName & generateSyncPin', () {
    test('loại bỏ path traversal và ký tự cấm Windows/Android', () {
      expect(sanitizeSyncFileName('../../etc/passwd'), 'passwd');
      expect(
        sanitizeSyncFileName(r'C:\Music\Bài: *1? "hay" <2>.mp3'),
        'Bài_ _1_ _hay_ _2_.mp3',
      );
      expect(sanitizeSyncFileName('..'), 'song');
      expect(sanitizeSyncFileName('   '), 'song');
      expect(sanitizeSyncFileName('file... '), 'file');
    });

    test('rút gọn tên quá dài nhưng giữ nguyên phần mở rộng', () {
      final longName = '${'a' * 220}.flac';
      final result = sanitizeSyncFileName(longName);
      expect(result.length <= 180, isTrue);
      expect(result.endsWith('.flac'), isTrue);
    });

    test('generateSyncPin luôn trả 6 chữ số', () {
      final pin = generateSyncPin(Random(42));
      expect(RegExp(r'^\d{6}$').hasMatch(pin), isTrue);
    });
  });

  group('computeSyncPlan', () {
    test('khớp bài theo (title, artist) không dấu và gộp metadata', () {
      final local = _manifest(
        songs: [
          _song(
            id: 'file:111',
            title: 'Lạc Trôi',
            artist: 'Sơn Tùng M-TP',
            isFavorite: false,
            playCount: 3,
            lastPlayedAtMs: 1000,
          ),
          _song(id: 'local_only', title: 'Riêng PC', artist: 'A'),
        ],
      );
      final remote = _manifest(
        songs: [
          _song(
            id: '999',
            title: 'lac troi',
            artist: 'son tung m-tp',
            isFavorite: true,
            playCount: 8,
            lastPlayedAtMs: 2000,
          ),
          _song(id: 'remote_only', title: 'Riêng Mobile', artist: 'B'),
        ],
      );

      final plan = computeSyncPlan(
        local: local,
        remote: remote,
        direction: SyncDirection.twoWay,
      );

      expect(plan.songsToDownload.map((s) => s.id), ['remote_only']);
      expect(plan.songsToUpload.map((s) => s.id), ['local_only']);
      expect(plan.localSongUpdates.length, 1);
      expect(plan.localSongUpdates.first.songId, 'file:111');
      expect(plan.localSongUpdates.first.isFavorite, isTrue);
      expect(plan.localSongUpdates.first.playCount, 8);
      expect(plan.localSongUpdates.first.lastPlayedAtMs, 2000);
      expect(plan.remoteSongUpdates, isEmpty);
    });

    test('gộp playlist không trùng và ánh xạ ID bài hát giữa 2 máy', () {
      final local = _manifest(
        songs: [_song(id: 'pc_1', title: 'Chạy Ngay Đi', artist: 'ST')],
        playlists: const [
          SyncPlaylistItem(
            id: 'pl_1',
            name: 'Nhạc Việt',
            songIds: ['pc_1'],
            createdAtMs: 100,
          ),
        ],
      );
      final remote = _manifest(
        songs: [
          _song(id: 'mb_1', title: 'Chay Ngay Di', artist: 'st'),
          _song(id: 'mb_2', title: 'Bài Mới', artist: 'Ca sĩ'),
        ],
        playlists: const [
          SyncPlaylistItem(
            id: 'pl_remote',
            name: 'nhac viet',
            songIds: ['mb_1', 'mb_2', 'mb_2'],
            createdAtMs: 200,
          ),
        ],
      );

      final plan = computeSyncPlan(
        local: local,
        remote: remote,
        direction: SyncDirection.twoWay,
      );

      expect(plan.playlistsToMerge.length, 1);
      expect(plan.playlistsToMerge.first.songIds, ['pc_1', 'mb_2']);
      expect(plan.localToRemotePlaylistId['pl_1'], 'pl_remote');
    });

    test('đồng bộ lyrics ưu tiên updatedAtMs mới hơn hoặc bản có timestamp',
        () {
      final local = _manifest(
        songs: [_song(id: 's1', title: 'A'), _song(id: 's2', title: 'B')],
        lyrics: const {
          's1': LyricsEntry(raw: 'plain', updatedAtMs: 1000),
          's2': LyricsEntry(raw: '[00:05.00] synced', updatedAtMs: 500),
        },
      );
      final remote = _manifest(
        songs: [_song(id: 's1', title: 'A'), _song(id: 's2', title: 'B')],
        lyrics: const {
          's1': LyricsEntry(raw: '[00:01.00] newer', updatedAtMs: 2000),
          's2': LyricsEntry(raw: 'plain', updatedAtMs: 500),
        },
      );

      final plan = computeSyncPlan(
        local: local,
        remote: remote,
        direction: SyncDirection.twoWay,
      );

      expect(plan.lyricsToPull['s1']?.raw, '[00:01.00] newer');
      expect(plan.lyricsToPush['s2']?.raw, '[00:05.00] synced');
    });

    test('chế độ pullFromServer và pushToServer tôn trọng đúng 1 chiều', () {
      final local = _manifest(
        songs: [_song(id: 'l1', title: 'Local')],
        playlists: const [
          SyncPlaylistItem(
              id: 'pl_l', name: 'L', songIds: ['l1'], createdAtMs: 1),
        ],
        lyrics: const {'l1': LyricsEntry(raw: 'L')},
      );
      final remote = _manifest(
        songs: [_song(id: 'r1', title: 'Remote')],
        playlists: const [
          SyncPlaylistItem(
              id: 'pl_r', name: 'R', songIds: ['r1'], createdAtMs: 1),
        ],
        lyrics: const {'r1': LyricsEntry(raw: 'R')},
      );

      final pull = computeSyncPlan(
        local: local,
        remote: remote,
        direction: SyncDirection.pullFromServer,
      );
      expect(pull.songsToDownload.map((s) => s.id), ['r1']);
      expect(pull.songsToUpload, isEmpty);
      expect(pull.playlistsToPush, isEmpty);
      expect(pull.lyricsToPush, isEmpty);

      final push = computeSyncPlan(
        local: local,
        remote: remote,
        direction: SyncDirection.pushToServer,
      );
      expect(push.songsToUpload.map((s) => s.id), ['l1']);
      expect(push.songsToDownload, isEmpty);
      expect(push.playlistsToPull, isEmpty);
      expect(push.lyricsToPull, isEmpty);
    });

    test('xử lý danh sách bài hát rỗng và bài có title rỗng không khớp nhầm',
        () {
      final emptyPlan = computeSyncPlan(
        local: _manifest(),
        remote: _manifest(),
        direction: SyncDirection.twoWay,
      );
      expect(emptyPlan.isEmpty, isTrue);
      expect(emptyPlan.totalTransfers, 0);

      final localOnlyEmptyTitle = _manifest(
        songs: [_song(id: 'l_empty', title: '', artist: 'Ca sĩ')],
      );
      final remoteOnlyEmptyTitle = _manifest(
        songs: [_song(id: 'r_empty', title: '   ', artist: 'Ca sĩ')],
      );
      final noCrossMatch = computeSyncPlan(
        local: localOnlyEmptyTitle,
        remote: remoteOnlyEmptyTitle,
        direction: SyncDirection.twoWay,
      );
      expect(noCrossMatch.localToRemoteSongId, isEmpty);
      expect(noCrossMatch.songsToDownload.map((s) => s.id), ['r_empty']);
      expect(noCrossMatch.songsToUpload.map((s) => s.id), ['l_empty']);
    });

    test('xử lý trùng lặp bài hát tiếng Việt có/không dấu (kể cả đ/Đ và NFD)',
        () {
      // NFD: "Đường" dạng tổ hợp + chữ đ/Đ
      const nfdTitle =
          'Đu\u031Bo\u031B\u0300ng Đe\u0302\u0301n Nga\u0300y Vinh Quang';
      final local = _manifest(
        songs: [
          _song(id: 'l1', title: nfdTitle, artist: 'Bức Tường'),
          _song(
              id: 'l2',
              title: 'Đường Đến Ngày Vinh Quang',
              artist: 'Bức Tường'),
        ],
      );
      final remote = _manifest(
        songs: [
          _song(
              id: 'r1',
              title: 'duong den ngay vinh quang',
              artist: 'buc tuong'),
        ],
      );

      final plan = computeSyncPlan(
        local: local,
        remote: remote,
        direction: SyncDirection.twoWay,
      );

      // l1 khớp 1-1 với r1; l2 là bản trùng thứ hai ở local chưa có đối ứng ở remote.
      expect(plan.remoteToLocalSongId['r1'], 'l1');
      expect(plan.songsToDownload, isEmpty);
      expect(plan.songsToUpload.map((s) => s.id), ['l2']);
    });

    test('bù file audio khi một bên chỉ có metadata (hasAudioFile = false)',
        () {
      final local = _manifest(
        songs: [
          _song(id: 's1', title: 'Thiếu ở local', hasAudio: false),
          _song(id: 's2', title: 'Thiếu ở remote', hasAudio: true),
        ],
      );
      final remote = _manifest(
        songs: [
          _song(id: 's1', title: 'Thiếu ở local', hasAudio: true),
          _song(id: 's2', title: 'Thiếu ở remote', hasAudio: false),
        ],
      );

      final twoWay = computeSyncPlan(
        local: local,
        remote: remote,
        direction: SyncDirection.twoWay,
      );
      expect(twoWay.songsToDownload.map((s) => s.id), ['s1']);
      expect(twoWay.songsToUpload.map((s) => s.id), ['s2']);

      final pullOnly = computeSyncPlan(
        local: local,
        remote: remote,
        direction: SyncDirection.pullFromServer,
      );
      expect(pullOnly.songsToDownload.map((s) => s.id), ['s1']);
      expect(pullOnly.songsToUpload, isEmpty);

      final pushOnly = computeSyncPlan(
        local: local,
        remote: remote,
        direction: SyncDirection.pushToServer,
      );
      expect(pushOnly.songsToUpload.map((s) => s.id), ['s2']);
      expect(pushOnly.songsToDownload, isEmpty);
    });

    test('playlist trùng ID hoặc trùng tên tiếng Việt có/không dấu', () {
      final local = _manifest(
        songs: [_song(id: 's1', title: 'A'), _song(id: 's2', title: 'B')],
        playlists: const [
          SyncPlaylistItem(
            id: 'same_id',
            name: 'Tên Cũ',
            songIds: ['s1'],
            createdAtMs: 100,
          ),
          SyncPlaylistItem(
            id: 'pl_l2',
            name: 'Đêm Nhạc Trữ Tình',
            songIds: ['s1'],
            createdAtMs: 100,
          ),
        ],
      );
      final remote = _manifest(
        songs: [_song(id: 's1', title: 'A'), _song(id: 's2', title: 'B')],
        playlists: const [
          SyncPlaylistItem(
            id: 'same_id',
            name: 'Tên Mới Khác',
            songIds: ['s1'],
            createdAtMs: 100,
          ),
          SyncPlaylistItem(
            id: 'pl_r2',
            name: 'dem nhac tru tinh',
            songIds: ['s1', 's2'],
            createdAtMs: 200,
          ),
        ],
      );

      final twoWay = computeSyncPlan(
        local: local,
        remote: remote,
        direction: SyncDirection.twoWay,
      );
      // same_id giống hệt danh sách bài -> không đưa vào playlistsToMerge.
      expect(twoWay.playlistsToMerge.map((p) => p.id), ['pl_l2']);
      expect(twoWay.playlistsToMerge.single.songIds, ['s1', 's2']);

      final pullOnly = computeSyncPlan(
        local: local,
        remote: remote,
        direction: SyncDirection.pullFromServer,
      );
      expect(pullOnly.playlistsToPull.map((p) => p.id), ['pl_l2']);
      expect(pullOnly.playlistsToPush, isEmpty);
      expect(pullOnly.playlistsToMerge, isEmpty);

      final pushOnly = computeSyncPlan(
        local: local,
        remote: remote,
        direction: SyncDirection.pushToServer,
      );
      // pl_r2 đã có đủ ['s1', 's2'] ở remote nên pushOnly không cần cập nhật gì.
      expect(pushOnly.playlistsToPush, isEmpty);
      expect(pushOnly.playlistsToPull, isEmpty);
    });

    test('lyrics cũ (không có updatedAtMs) vs mới (có updatedAtMs)', () {
      final local = _manifest(
        songs: [
          _song(id: 's1', title: 'Plain cũ vs Plain mới'),
          _song(id: 's2', title: 'Synced cũ vs Plain mới'),
          _song(id: 's3', title: 'Cũ vs Cũ'),
        ],
        lyrics: const {
          's1': LyricsEntry(raw: 'lời cũ'),
          's2': LyricsEntry(raw: '[00:05.00] lời synced cũ'),
          's3': LyricsEntry(raw: 'lời local cũ'),
        },
      );
      final remote = _manifest(
        songs: [
          _song(id: 's1', title: 'Plain cũ vs Plain mới'),
          _song(id: 's2', title: 'Synced cũ vs Plain mới'),
          _song(id: 's3', title: 'Cũ vs Cũ'),
        ],
        lyrics: const {
          's1': LyricsEntry(raw: 'lời mới', updatedAtMs: 1700000000000),
          's2': LyricsEntry(raw: 'lời plain mới', updatedAtMs: 1700000000000),
          's3': LyricsEntry(raw: 'lời remote cũ'),
        },
      );

      final twoWay = computeSyncPlan(
        local: local,
        remote: remote,
        direction: SyncDirection.twoWay,
      );
      // s1: cùng dạng plain, remote có updatedAtMs -> pull remote.
      expect(twoWay.lyricsToPull['s1']?.raw, 'lời mới');
      // s2: local có timestamp LRC còn remote chỉ là plain -> giữ và push local.
      expect(twoWay.lyricsToPush['s2']?.raw, '[00:05.00] lời synced cũ');
      // s3: cùng thiếu updatedAtMs và cùng dạng -> ngang nhau, twoWay không ghi đè.
      expect(twoWay.lyricsToPull.containsKey('s3'), isFalse);
      expect(twoWay.lyricsToPush.containsKey('s3'), isFalse);

      // Khi pullFromServer: s3 ngang nhau nhưng chiều pull ưu tiên remote.
      final pullOnly = computeSyncPlan(
        local: local,
        remote: remote,
        direction: SyncDirection.pullFromServer,
      );
      expect(pullOnly.lyricsToPull['s3']?.raw, 'lời remote cũ');
      expect(pullOnly.lyricsToPush, isEmpty);

      // Khi pushToServer: s3 ngang nhau nhưng chiều push ưu tiên local.
      final pushOnly = computeSyncPlan(
        local: local,
        remote: remote,
        direction: SyncDirection.pushToServer,
      );
      expect(pushOnly.lyricsToPush['s3']?.raw, 'lời local cũ');
      expect(pushOnly.lyricsToPull, isEmpty);
    });
  });

  group('LyricsEntry.fromMap backward compatibility', () {
    test('đọc dữ liệu Hive cũ chưa có updatedAtMs và lrcDurationSec', () {
      final legacyMap = <String, dynamic>{
        'raw': '[00:12.34] Dòng lời cũ',
        'offsetMs': -250,
        'useSynced': true,
        'source': 'lrclib',
      };
      final entry = LyricsEntry.fromMap(legacyMap);
      expect(entry, isNotNull);
      expect(entry!.raw, '[00:12.34] Dòng lời cũ');
      expect(entry.offsetMs, -250);
      expect(entry.useSynced, isTrue);
      expect(entry.source, 'lrclib');
      expect(entry.lrcDurationSec, isNull);
      expect(entry.updatedAtMs, isNull);
    });

    test('bỏ qua an toàn khi updatedAtMs sai kiểu và giữ đúng khi round-trip',
        () {
      final malformed = LyricsEntry.fromMap({
        'raw': 'Lời bài hát',
        'offsetMs': 'bad',
        'useSynced': 'yes',
        'source': 123,
        'lrcDurationSec': '200',
        'updatedAtMs': '1710000000000',
      });
      expect(malformed, isNotNull);
      expect(malformed!.offsetMs, 0);
      expect(malformed.useSynced, isTrue);
      expect(malformed.source, 'manual');
      expect(malformed.lrcDurationSec, isNull);
      expect(malformed.updatedAtMs, isNull);

      expect(LyricsEntry.fromMap({'raw': '   '}), isNull);
      expect(LyricsEntry.fromMap('not-a-map'), isNull);

      const full = LyricsEntry(
        raw: '[00:01.00] Test',
        offsetMs: 50,
        useSynced: false,
        source: 'tap_sync',
        lrcDurationSec: 215,
        updatedAtMs: 1712345678901,
      );
      final roundTrip = LyricsEntry.fromMap(full.toMap());
      expect(roundTrip, isNotNull);
      expect(roundTrip!.updatedAtMs, 1712345678901);
      expect(roundTrip.lrcDurationSec, 215);
      expect(roundTrip.useSynced, isFalse);
    });
  });
}
