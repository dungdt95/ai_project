import 'dart:io';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/audio/audio_handler.dart';
import 'core/audio/player_provider.dart';
import 'core/database/hive_boxes.dart';
import 'core/platform/platform_info.dart';
import 'core/theme/app_theme.dart';
import 'features/library/presentation/library_screen.dart';
import 'features/library/presentation/widgets/mini_player.dart';
import 'features/player/presentation/desktop_player_bar.dart';
import 'features/player/presentation/now_playing_screen.dart';
import 'features/settings/presentation/settings_screen.dart';
import 'features/sync/presentation/sync_screen.dart';
import 'features/youtube/presentation/download_notifier.dart';
import 'features/youtube/presentation/preview_player.dart';
import 'features/youtube/presentation/youtube_screen.dart';
import 'services/app_update_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (isMobilePlatform) {
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ));
  }

  await HiveBoxes.init();

  // audio_service không hỗ trợ Windows Desktop; trên PC khởi tạo handler trực tiếp.
  final MusicAudioHandler audioHandler;
  if (isDesktopPlatform) {
    audioHandler = MusicAudioHandler();
  } else {
    audioHandler = await AudioService.init(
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
  }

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
    if (isMobilePlatform && Platform.isAndroid) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        AppUpdateService.checkAndPrompt(context);
      });
    }
  }

  static const _screens = [
    LibraryScreen(),
    YoutubeScreen(),
    SyncScreen(),
    SettingsScreen(),
  ];

  void _selectTab(int i) {
    // Rời tab YouTube thì dừng nghe thử.
    if (i != 1) ref.read(previewPlayerProvider.notifier).stop();
    setState(() => _tab = i);
  }

  @override
  Widget build(BuildContext context) {
    // Lỗi phát nhạc từ bất kỳ đâu (tự chuyển bài, màn hình khoá...) hiện ở đây.
    ref.listen<AsyncValue<String>>(playerErrorProvider, (_, next) {
      final msg = next.valueOrNull;
      if (msg == null) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(msg), duration: const Duration(seconds: 6)),
        );
    });

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 800) {
          return Scaffold(
            body: Column(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      _DesktopSidebar(
                        selectedIndex: _tab,
                        onSelect: _selectTab,
                      ),
                      Expanded(
                        child: IndexedStack(index: _tab, children: _screens),
                      ),
                    ],
                  ),
                ),
                const DesktopPlayerBar(),
              ],
            ),
          );
        }

        final mobileIndex = _tab < 3 ? _tab : 0;
        return Scaffold(
          body: IndexedStack(index: mobileIndex, children: _screens),
          bottomNavigationBar: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // MiniPlayer tự ẩn khi chưa có bài; đặt ở đây để dùng chung cho mọi tab.
              MiniPlayer(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const NowPlayingScreen()),
                ),
              ),
              BottomNavigationBar(
                currentIndex: mobileIndex,
                onTap: _selectTab,
                items: const [
                  BottomNavigationBarItem(
                    icon: Icon(Icons.library_music),
                    label: 'Thư viện',
                  ),
                  BottomNavigationBarItem(
                    icon: Icon(Icons.download),
                    label: 'YouTube',
                  ),
                  BottomNavigationBarItem(
                    icon: Icon(Icons.sync),
                    label: 'Đồng bộ',
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.selectedIndex,
    required this.onSelect,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  static const _items = [
    (icon: Icons.library_music, label: 'Thư viện'),
    (icon: Icons.download, label: 'YouTube'),
    (icon: Icons.sync, label: 'Đồng bộ PC ↔ Mobile'),
    (icon: Icons.settings_outlined, label: 'Cài đặt'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 220,
      decoration: const BoxDecoration(
        color: Color(0xFF121212),
        border: Border(right: BorderSide(color: Colors.white12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 20, 16, 18),
            child: Row(
              children: [
                Icon(Icons.music_note, color: Color(0xFF1DB954), size: 28),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Music Player',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          for (var i = 0; i < _items.length; i++)
            _SidebarTile(
              icon: _items[i].icon,
              label: _items[i].label,
              selected: selectedIndex == i,
              onTap: () => onSelect(i),
            ),
        ],
      ),
    );
  }
}

class _SidebarTile extends StatelessWidget {
  const _SidebarTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Material(
        color: selected ? const Color(0xFF282828) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: selected ? const Color(0xFF1DB954) : Colors.white70,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? Colors.white : Colors.white70,
                      fontSize: 13.5,
                      fontWeight:
                          selected ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
