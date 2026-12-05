import 'package:hive_flutter/hive_flutter.dart';
import '../../features/library/domain/song.dart';
import '../../features/library/domain/playlist.dart';

class HiveBoxes {
  static const songBox = 'songs';
  static const playlistBox = 'playlists';
  static const settingsBox = 'settings';
  static const lyricsBox = 'lyrics';

  // Key trong box settings (không kiểu).
  static const keyPlayback = 'playback_snapshot';
  static const keyDownloadQueue = 'download_queue';
  static const keyPlaybackSpeed = 'playback_speed';

  static Future<void> init() async {
    await Hive.initFlutter();
    Hive.registerAdapter(SongAdapter());
    Hive.registerAdapter(PlaylistAdapter());
    await Hive.openBox<Song>(songBox);
    await Hive.openBox<Playlist>(playlistBox);
    await Hive.openBox(settingsBox);
    await Hive.openBox(lyricsBox);
  }

  static Box<Song> get songs => Hive.box<Song>(songBox);
  static Box<Playlist> get playlists => Hive.box<Playlist>(playlistBox);
  static Box get settings => Hive.box(settingsBox);
  static Box get lyrics => Hive.box(lyricsBox);
}
