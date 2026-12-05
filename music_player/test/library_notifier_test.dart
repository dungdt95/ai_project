import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/core/audio/player_provider.dart';
import 'package:music_player/features/library/domain/song.dart';

Song _song(String id, String title, {int durationMs = 1000}) => Song(
      id: id,
      title: title,
      artist: 'a',
      album: 'b',
      filePath: '/x/$id.mp3',
      durationMs: durationMs,
      addedAt: DateTime(2026, 1, 1),
    );

void main() {
  group('LibraryNotifier', () {
    test('nạp danh sách ban đầu và sắp xếp theo tên', () {
      final n = LibraryNotifier(initial: [_song('2', 'B'), _song('1', 'A')]);
      expect(n.state.map((s) => s.id), ['1', '2']);
    });

    test('updateFilePath đổi đường dẫn, giữ id, phát state mới', () async {
      final n = LibraryNotifier(initial: [_song('1', 'A')]);
      final before = n.state;
      final r = await n.updateFilePath('1', '/Music/MusicPlayer/A.mp3');
      expect(r?.id, '1');
      expect(n.state.single.filePath, '/Music/MusicPlayer/A.mp3');
      expect(identical(n.state, before), isFalse);
      expect(await n.updateFilePath('zzz', '/x'), isNull);
    });

    test('toggleFavorite đảo trạng thái và phát state mới', () async {
      final n = LibraryNotifier(initial: [_song('1', 'A')]);
      final before = n.state;
      expect(await n.toggleFavorite('1'), true);
      expect(n.state.single.isFavorite, true);
      expect(identical(n.state, before), isFalse);
      expect(await n.toggleFavorite('1'), false);
      expect(await n.toggleFavorite('zzz'), isNull);
    });

    test('recordPlay tăng playCount và đặt lastPlayedAt', () {
      final n = LibraryNotifier(initial: [_song('1', 'A')]);
      final t = DateTime(2026, 5, 1);
      n.recordPlay('1', at: t);
      n.recordPlay('1');
      n.recordPlay('zzz');
      expect(n.state.single.playCount, 2);
      expect(n.state.single.lastPlayedAt, isNotNull);
    });

    test('addSongs thêm bài mới', () {
      final n = LibraryNotifier(initial: [_song('1', 'A')]);
      n.addSongs([_song('2', 'B')]);
      expect(n.state.length, 2);
    });

    test('addSongs upsert theo id, không tạo bản trùng', () {
      final n = LibraryNotifier(initial: [_song('1', 'Cũ')]);
      n.addSongs([_song('1', 'Mới'), _song('2', 'B')]);
      expect(n.state.length, 2);
      expect(n.state.firstWhere((s) => s.id == '1').title, 'Mới');
    });

    test('addSongs trùng id ngay trong lô: giữ bản cuối', () {
      final n = LibraryNotifier();
      n.addSongs([_song('1', 'A1'), _song('1', 'A2')]);
      expect(n.state.length, 1);
      expect(n.state.single.title, 'A2');
    });

    test('updateDuration chỉ cập nhật bài có durationMs == 0', () {
      final n = LibraryNotifier(
          initial: [_song('1', 'A', durationMs: 0), _song('2', 'B', durationMs: 500)]);
      n.updateDuration('1', 3000);
      n.updateDuration('2', 9000);
      expect(n.state.firstWhere((s) => s.id == '1').durationMs, 3000);
      expect(n.state.firstWhere((s) => s.id == '2').durationMs, 500);
    });
  });
}
