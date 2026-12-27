import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/audio/audio_handler.dart';
import 'core/audio/player_provider.dart';
import 'core/database/hive_boxes.dart';
import 'core/theme/app_theme.dart';
import 'features/library/presentation/library_screen.dart';
import 'features/library/presentation/widgets/mini_player.dart';
import 'features/player/presentation/now_playing_screen.dart';
import 'features/youtube/presentation/download_notifier.dart';
import 'features/youtube/presentation/preview_player.dart';
import 'features/youtube/presentation/youtube_screen.dart';
import 'services/app_update_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));

  await HiveBoxes.init();

  final audioHandler = await AudioService.init(
    builder: () => MusicAudioHandler(),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.daotrongdung.music_player.audio',
      androidNotificationChannelName: 'Music Playback',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
      fastForwardInterval: Duration(seconds: 10),
      rewindInterval: Duration(seconds: 10),
    ),
  );

  runApp(
    ProviderScope(
      overrides: [
        audioHandlerProvider.overrideWithValue(audioHandler),
      ],
      child: const MusicPlayerApp(),
    ),
  );
}

class MusicPlayerApp extends StatelessWidget {
  const MusicPlayerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Music Player',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: const _HomeShell(),
    );
  }
}

class _HomeShell extends ConsumerStatefulWidget {
  const _HomeShell();

  @override
  ConsumerState<_HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<_HomeShell> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    // Thư viện đã nạp đồng bộ từ Hive trong provider; khôi phục sau frame đầu, không trong build.
    Future.microtask(() {
      if (!mounted) return;
      ref.read(playerProvider.notifier).restore(ref.read(libraryProvider));
      // Chỉ nạp danh sách bài tải dở; việc tải tiếp do người dùng chọn ở tab YouTube.
      ref.read(downloadProvider.notifier).restoreSaved();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      AppUpdateService.checkAndPrompt(context);
    });
  }

  static const _screens = [
    LibraryScreen(),
    YoutubeScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    // Lỗi phát nhạc từ bất kỳ đâu (tự chuyển bài, màn hình khoá...) hiện ở đây.
    ref.listen<AsyncValue<String>>(playerErrorProvider, (_, next) {
      final msg = next.valueOrNull;
      if (msg == null) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 6)));
    });
    return Scaffold(
      body: IndexedStack(index: _tab, children: _screens),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // MiniPlayer tự ẩn khi chưa có bài; đặt ở đây để dùng chung cho mọi tab.
          MiniPlayer(
            onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const NowPlayingScreen())),
          ),
          BottomNavigationBar(
            currentIndex: _tab,
            onTap: (i) {
              // Rời tab YouTube thì dừng nghe thử.
              if (i != 1) ref.read(previewPlayerProvider.notifier).stop();
              setState(() => _tab = i);
            },
            items: const [
              BottomNavigationBarItem(
                icon: Icon(Icons.library_music),
                label: 'Thư viện',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.download),
                label: 'YouTube',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
