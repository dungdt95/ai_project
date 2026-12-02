import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/core/audio/playback_resume.dart';
import 'package:music_player/features/library/domain/song.dart';

Song _song(String id) => Song(
      id: id,
      title: id,
      artist: 'a',
      album: 'b',
      filePath: '/x/$id.mp3',
      durationMs: 1000,
      addedAt: DateTime(2026, 1, 1),
    );

void main() {
  group('PlaybackSnapshot', () {
    test('round-trip', () {
      const s = PlaybackSnapshot(
          queueIds: ['a', 'b'], index: 1, positionMs: 1234, shuffle: true, repeat: 'all');
      final r = PlaybackSnapshot.fromMap(s.toMap())!;
      expect(r.queueIds, ['a', 'b']);
      expect(r.index, 1);
      expect(r.positionMs, 1234);
      expect(r.shuffle, true);
      expect(r.repeat, 'all');
    });

    test('dữ liệu hỏng/thiếu trả null', () {
      expect(PlaybackSnapshot.fromMap(null), isNull);
      expect(PlaybackSnapshot.fromMap('x'), isNull);
      expect(PlaybackSnapshot.fromMap({}), isNull);
      expect(PlaybackSnapshot.fromMap({'queueIds': [], 'index': 0}), isNull);
      expect(PlaybackSnapshot.fromMap({'queueIds': [1, 2], 'index': 0}), isNull);
      expect(PlaybackSnapshot.fromMap({'queueIds': ['a'], 'index': 'x'}), isNull);
    });

    test('index ngoài biên trả null', () {
      expect(PlaybackSnapshot.fromMap({'queueIds': ['a'], 'index': 1}), isNull);
      expect(PlaybackSnapshot.fromMap({'queueIds': ['a'], 'index': -1}), isNull);
    });

    test('field phụ thiếu dùng mặc định', () {
      final r = PlaybackSnapshot.fromMap({'queueIds': ['a'], 'index': 0, 'positionMs': -5})!;
      expect(r.positionMs, 0);
      expect(r.shuffle, false);
      expect(r.repeat, 'none');
    });
  });

  group('filterPlayable', () {
    final queue = [_song('a'), _song('b'), _song('c'), _song('d')];

    test('giữ đúng bài được chọn khi lọc bài đứng trước', () async {
      final r = await filterPlayable(
          queue, 2, (p) async => !p.contains('/a.') && !p.contains('/b.'));
      expect(r.songs.map((s) => s.id), ['c', 'd']);
      expect(r.index, 0);
      expect(r.skipped, 2);
      expect(r.selectedMissing, false);
    });

    test('đủ file thì không bỏ bài nào', () async {
      final r = await filterPlayable(queue, 3, (_) async => true);
      expect(r.songs.length, 4);
      expect(r.index, 3);
      expect(r.skipped, 0);
    });

    test('bài được chọn mất file', () async {
      final r = await filterPlayable(queue, 1, (p) async => !p.contains('/b.'));
      expect(r.selectedMissing, true);
      expect(r.songs, isEmpty);
    });

    test('index ngoài biên coi như không phát được', () async {
      final r = await filterPlayable(queue, 9, (_) async => true);
      expect(r.selectedMissing, true);
    });
  });
}
