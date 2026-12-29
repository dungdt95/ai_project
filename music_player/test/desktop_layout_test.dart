import 'dart:async';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/core/audio/audio_handler.dart';
import 'package:music_player/core/audio/player_provider.dart';
import 'package:music_player/core/theme/app_theme.dart';
import 'package:music_player/features/library/domain/song.dart';
import 'package:music_player/features/player/presentation/desktop_player_bar.dart';

class _FakeAudioHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler
    implements MusicAudioHandler {
  final _errors = StreamController<String>.broadcast();
  final _actions = StreamController<String>.broadcast();
  final _position = StreamController<Duration>.broadcast();
  final _index = StreamController<int?>.broadcast();
  final _duration = StreamController<Duration?>.broadcast();
  final _volume = StreamController<double>.broadcast();
  final _completed = StreamController<void>.broadcast();

  double _vol = 0.8;
  bool _playing = false;
  Duration _pos = Duration.zero;
  int? _curIdx;
  Duration? _dur;

  @override
  Stream<String> get errorStream => _errors.stream;

  @override
  Stream<String> get notificationActionStream => _actions.stream;

  @override
  Stream<Duration> get positionStream => _position.stream;

  @override
  Stream<int?> get currentIndexStream => _index.stream;

  @override
  Stream<Duration?> get durationStream => _duration.stream;

  @override
  double get volume => _vol;

  @override
  Stream<double> get volumeStream => _volume.stream;

  @override
  Future<void> setVolume(double volume) async {
    _vol = volume.clamp(0.0, 1.0);
    _volume.add(_vol);
  }

  @override
  bool get playing => _playing;

  @override
  Duration get position => _pos;

  @override
  int? get currentIndex => _curIdx;

  @override
  Duration? get duration => _dur;

  @override
  Stream<void> get completedStream => _completed.stream;

  @override
  void setFavoriteState(bool favorite) {}

  @override
  void reportError(Object e) => _errors.add('$e');

  @override
  void reportMessage(String message) => _errors.add(message);

  @override
  Future<void> setQueueFromSongs(List<Song> songs, int startIndex,
      {Duration initialPosition = Duration.zero}) async {
    _curIdx = startIndex;
    _pos = initialPosition;
  }

  @override
  Future<void> removeQueueItemWhere(String filePath) async {}

  @override
  Future<void> moveQueueItem(int oldIndex, int newIndex,
      {bool afterCurrent = false}) async {}

  @override
  Future<void> insertSongAt(int index, Song song,
      {bool afterCurrent = false}) async {}

  @override
  void updateSongInfo(Song song) {}

  @override
  Future<void> play() async => _playing = true;

  @override
  Future<void> pause() async => _playing = false;

  @override
  Future<void> seek(Duration position) async => _pos = position;

  @override
  Future<void> setSpeed(double speed) async {}

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {}

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {}

  Future<void> dispose() async {
    await _errors.close();
    await _actions.close();
    await _position.close();
    await _index.close();
    await _duration.close();
    await _volume.close();
    await _completed.close();
  }
}

class _FakePlayerNotifier extends PlayerNotifier {
  _FakePlayerNotifier(super.handler, PlayerState initial) {
    state = initial;
  }
}

Song _song({bool favorite = false}) => Song(
      id: 'song_1',
      title: 'Tên Bài Hát Tiếng Việt Rất Dài Để Kiểm Tra Tràn Khung',
      artist: 'Nghệ Sĩ Có Tên Khá Dài',
      album: 'Album',
      filePath: '/music/song_1.mp3',
      durationMs: 210000,
      addedAt: DateTime(2026),
      isFavorite: favorite,
    );

void main() {
  Future<void> pumpBar(
    WidgetTester tester,
    Size size, {
    required _FakeAudioHandler handler,
    required PlayerState playerState,
    List<Song> songs = const [],
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          audioHandlerProvider.overrideWithValue(handler),
          libraryProvider.overrideWith((_) => LibraryNotifier(initial: songs)),
          playerProvider.overrideWith(
            (_) => _FakePlayerNotifier(handler, playerState),
          ),
          playerPositionProvider.overrideWith(
            (_) => Stream.value(const Duration(seconds: 45)),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(
            bottomNavigationBar: DesktopPlayerBar(),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  group('DesktopPlayerBar', () {
    testWidgets('hiển thị trạng thái chưa chọn bài ở 1280x800 không overflow',
        (tester) async {
      final handler = _FakeAudioHandler();
      addTearDown(handler.dispose);

      await pumpBar(
        tester,
        const Size(1280, 800),
        handler: handler,
        playerState: const PlayerState(),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Chưa chọn bài hát'), findsOneWidget);
      expect(find.text('1.0x'), findsOneWidget);
    });

    testWidgets(
        'hiển thị bài đang phát, toggle yêu thích và tắt/bật tiếng ở 1280x800',
        (tester) async {
      final handler = _FakeAudioHandler();
      addTearDown(handler.dispose);
      final song = _song(favorite: false);

      await pumpBar(
        tester,
        const Size(1280, 800),
        handler: handler,
        songs: [song],
        playerState: PlayerState(
          currentSong: song,
          queue: [song],
          currentIndex: 0,
          isPlaying: true,
          duration: const Duration(minutes: 3, seconds: 30),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text(song.title), findsOneWidget);
      expect(find.text(song.artist), findsOneWidget);
      expect(find.text('00:45'), findsOneWidget);
      expect(find.text('03:30'), findsOneWidget);

      await tester.tap(find.byTooltip('Yêu thích'));
      await tester.pump();
      expect(find.byTooltip('Bỏ yêu thích'), findsOneWidget);

      await tester.tap(find.byTooltip('Tắt tiếng'));
      await tester.pump();
      expect(handler.volume, 0.0);
      expect(find.byTooltip('Bật tiếng'), findsOneWidget);
    });

    testWidgets(
        'không overflow tại ngưỡng chiều rộng Desktop tối thiểu 800x600',
        (tester) async {
      final handler = _FakeAudioHandler();
      addTearDown(handler.dispose);
      final song = _song();

      await pumpBar(
        tester,
        const Size(800, 600),
        handler: handler,
        songs: [song],
        playerState: PlayerState(
          currentSong: song,
          queue: [song],
          currentIndex: 0,
          duration: const Duration(minutes: 3),
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });
}
