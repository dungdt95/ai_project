import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/audio/player_provider.dart';
import '../../../core/storage/app_dirs.dart';
import '../data/local_music_repo.dart';
import '../domain/song.dart';
import '../../player/presentation/now_playing_screen.dart';
import '../../settings/presentation/settings_screen.dart';
import 'playlist/playlist_screen.dart';
import 'widgets/play_feedback.dart';
import 'widgets/song_tile.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen>
    with SingleTickerProviderStateMixin {
  final _repo = LocalMusicRepo();
  bool _loading = false;
  String _search = '';
  final _searchCtrl = TextEditingController();
  late TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    setState(() => _loading = true);
    final found = await _repo.scanStorage();
    if (found.isNotEmpty) {
      ref.read(libraryProvider.notifier).addSongs(found);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Tìm thấy ${found.length} bài mới')),
        );
      }
    } else if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Không tìm thấy bài nào mới')));
    }
    setState(() => _loading = false);
  }

  Future<void> _pickFiles() async {
    setState(() => _loading = true);
    final added = await _repo.pickFiles();
    if (added.isNotEmpty) ref.read(libraryProvider.notifier).addSongs(added);
    setState(() => _loading = false);
  }

  Future<void> _removeSong(Song song) async {
    final musicDir = await AppDirs.musicDir();
    if (!mounted) return;
    // Chỉ file nằm trong thư mục app mới được phép xoá khỏi máy.
    final canDeleteFile = isAppOwnedFile(song.filePath, musicDir.path);
    final result = await showDialog<({bool deleteFile})>(
      context: context,
      builder: (_) => _RemoveSongDialog(title: song.title, canDeleteFile: canDeleteFile),
    );
    if (result == null || !mounted) return;

    // Phải gỡ khỏi hàng đợi player trước khi xoá file.
    await ref.read(playerProvider.notifier).removeFromQueue(song.filePath);
    await _repo.removeSong(song, deleteFile: result.deleteFile && canDeleteFile);
    await ref.read(playlistProvider.notifier).removeSongEverywhere(song.id);
    if (!mounted) return;
    ref.read(libraryProvider.notifier).removeSong(song.id);
  }

  Future<void> _playSong(List<Song> songs, int index) async {
    final result = await ref.read(playerProvider.notifier).playSong(songs, index);
    if (!mounted) return;
    if (!showPlayFeedback(context, result)) return;
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const NowPlayingScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final allSongs = ref.watch(libraryProvider);
    final sortMode = ref.read(libraryProvider.notifier).sortMode;
    final q = _search.toLowerCase();
    final songs = q.isEmpty
        ? allSongs
        : allSongs
            .where((s) =>
                s.title.toLowerCase().contains(q) ||
                s.artist.toLowerCase().contains(q))
            .toList();
    // Chỉ rebuild khi đổi bài/trạng thái phát, không theo vị trí.
    final playingId =
        ref.watch(playerProvider.select((s) => s.isPlaying ? s.currentSong?.id : null));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Thư viện'),
        bottom: TabBar(
          controller: _tabCtrl,
          indicatorColor: const Color(0xFF1DB954),
          labelColor: const Color(0xFF1DB954),
          unselectedLabelColor: Colors.white54,
          tabs: const [Tab(text: 'Bài hát'), Tab(text: 'Playlist')],
        ),
        actions: [
          // Sort menu
          PopupMenuButton<SortMode>(
            icon: const Icon(Icons.sort),
            color: const Color(0xFF282828),
            onSelected: (m) => ref.read(libraryProvider.notifier).setSort(m),
            itemBuilder: (_) => [
              _sortItem(SortMode.title, 'Tên bài hát', sortMode),
              _sortItem(SortMode.artist, 'Nghệ sĩ', sortMode),
              _sortItem(SortMode.recentlyAdded, 'Mới thêm', sortMode),
            ],
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Center(
                child: SizedBox(width: 20, height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2)),
              ),
            )
          else ...[
            IconButton(
                icon: const Icon(Icons.folder_open),
                tooltip: 'Chọn file',
                onPressed: _pickFiles),
            IconButton(
                icon: const Icon(Icons.search),
                tooltip: 'Quét nhạc',
                onPressed: _scan),
          ],
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Cài đặt AI & Sao lưu',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Search bar (only on songs tab)
          AnimatedBuilder(
            animation: _tabCtrl,
            builder: (_, __) => _tabCtrl.index == 0
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _search = v),
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Tìm bài hát, nghệ sĩ...',
                        hintStyle: const TextStyle(color: Colors.white38),
                        prefixIcon: const Icon(Icons.search, color: Colors.white38),
                        suffixIcon: _search.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, color: Colors.white38),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _search = '');
                                })
                            : null,
                        filled: true,
                        fillColor: const Color(0xFF282828),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),

          Expanded(
            child: TabBarView(
              controller: _tabCtrl,
              children: [
                // ── Songs tab ──────────────────────────────────────────────
                songs.isEmpty
                    ? _EmptyState(onPick: _pickFiles, onScan: _scan)
                    : ListView.builder(
                        itemCount: songs.length,
                        itemBuilder: (ctx, i) => SongTile(
                          song: songs[i],
                          isPlaying: playingId == songs[i].id,
                          onTap: () => _playSong(songs, i),
                          onRemove: () => _removeSong(songs[i]),
                        ),
                      ),

                // ── Playlist tab ───────────────────────────────────────────
                const SingleChildScrollView(child: PlaylistScreen()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  PopupMenuItem<SortMode> _sortItem(SortMode mode, String label, SortMode current) =>
      PopupMenuItem(
        value: mode,
        child: Row(children: [
          Icon(current == mode ? Icons.radio_button_checked : Icons.radio_button_off,
              color: const Color(0xFF1DB954), size: 18),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(color: Colors.white)),
        ]),
      );
}

class _RemoveSongDialog extends StatefulWidget {
  const _RemoveSongDialog({required this.title, required this.canDeleteFile});
  final String title;
  final bool canDeleteFile;

  @override
  State<_RemoveSongDialog> createState() => _RemoveSongDialogState();
}

class _RemoveSongDialogState extends State<_RemoveSongDialog> {
  bool _deleteFile = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF282828),
      title: const Text('Xoá khỏi thư viện?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('"${widget.title}" sẽ bị gỡ khỏi thư viện và mọi playlist.'),
          if (widget.canDeleteFile)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              activeColor: const Color(0xFF1DB954),
              value: _deleteFile,
              onChanged: (v) => setState(() => _deleteFile = v ?? false),
              title: const Text('Xoá cả file trên máy'),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Huỷ'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, (deleteFile: _deleteFile)),
          child: const Text('Xoá', style: TextStyle(color: Colors.redAccent)),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onPick, required this.onScan});
  final VoidCallback onPick;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.music_note, size: 80, color: Colors.white24),
          const SizedBox(height: 16),
          const Text('Chưa có bài hát nào',
              style: TextStyle(color: Colors.white54, fontSize: 16)),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: onPick,
            icon: const Icon(Icons.folder_open),
            label: const Text('Chọn file âm nhạc'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1DB954),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: onScan,
            icon: const Icon(Icons.search, color: Colors.white54),
            label: const Text('Quét toàn bộ máy',
                style: TextStyle(color: Colors.white54)),
          ),
        ],
      ),
    );
  }
}
