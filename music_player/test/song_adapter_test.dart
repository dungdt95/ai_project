import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:music_player/features/library/domain/song.dart';

/// Adapter như bản v2 (chỉ 8 field) để tạo bản ghi cũ.
class _LegacySongAdapter extends TypeAdapter<Song> {
  @override
  final int typeId = 0;

  @override
  Song read(BinaryReader reader) => throw UnimplementedError();

  @override
  void write(BinaryWriter writer, Song obj) {
    writer
      ..writeByte(8)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.title)
      ..writeByte(2)
      ..write(obj.artist)
      ..writeByte(3)
      ..write(obj.album)
      ..writeByte(4)
      ..write(obj.filePath)
      ..writeByte(5)
      ..write(obj.durationMs)
      ..writeByte(6)
      ..write(obj.artworkPath)
      ..writeByte(7)
      ..write(obj.addedAt);
  }
}

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('song_adapter_test'));

  tearDown(() async {
    await Hive.close();
    dir.deleteSync(recursive: true);
  });

  Song base({bool fav = false, int plays = 0, DateTime? last}) => Song(
        id: 'a',
        title: 'T',
        artist: 'A',
        album: 'B',
        filePath: '/a.mp3',
        durationMs: 1234,
        addedAt: DateTime.fromMillisecondsSinceEpoch(1700000000000),
        isFavorite: fav,
        playCount: plays,
        lastPlayedAt: last,
      );

  test('bản ghi 8 field cũ đọc được, field mới lấy mặc định', () async {
    Hive.init(dir.path);
    Hive.registerAdapter(_LegacySongAdapter(), override: true);
    var box = await Hive.openBox<Song>('songs');
    await box.put('a', base());
    await box.close();

    Hive.registerAdapter(SongAdapter(), override: true);
    box = await Hive.openBox<Song>('songs');
    final s = box.get('a')!;
    expect(s.title, 'T');
    expect(s.durationMs, 1234);
    expect(s.isFavorite, false);
    expect(s.playCount, 0);
    expect(s.lastPlayedAt, isNull);
  });

  test('field mới ghi rồi đọc lại đúng', () async {
    Hive.init(dir.path);
    Hive.registerAdapter(SongAdapter(), override: true);
    var box = await Hive.openBox<Song>('songs');
    final t = DateTime.fromMillisecondsSinceEpoch(1710000000000);
    await box.put('a', base(fav: true, plays: 7, last: t));
    await box.close();

    box = await Hive.openBox<Song>('songs');
    final s = box.get('a')!;
    expect(s.isFavorite, true);
    expect(s.playCount, 7);
    expect(s.lastPlayedAt, t);
  });
}
