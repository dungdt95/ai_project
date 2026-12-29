import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/audio/player_provider.dart';
import '../../../core/platform/platform_info.dart';
import '../../../core/storage/app_dirs.dart';
import '../data/local_music_repo.dart';
import '../domain/song.dart';
import '../domain/song_groups.dart';
import '../../player/presentation/now_playing_screen.dart';
import '../../settings/presentation/settings_screen.dart';
import 'missing_songs.dart';
import 'playlist/playlist_screen.dart';
import 'song_group_screen.dart';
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
  // (đã xử lý, tổng) khi đang quét; null khi không quét.
  ({int done, int total})? _scanProgress;
  String _search = '';
  final _searchCtrl = TextEditingController();
  late TabController _tabCtrl;
  // Cache chuỗi đã fold theo id để gõ phím không fold lại cả thư viện; xoá khi thư viện đổi.
  final _foldCache = <String, String>{};
  List<Song>? _foldCacheFor;
  // Nhóm Nghệ sĩ/Album chỉ tính lại khi thư viện đổi (không theo phím gõ/đổi bài).
  List<SongGroup> _artistGroups = const [];
  List<SongGroup> _albumGroups = const [];

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _scanProgress = (done: 0, total: 0);
    });
    ScanResult? result;
    try {
      result = await _repo.scanStorage(
        onProgress: (done, total) {
          if (mounted) {
            setState(() => _scanProgress = (done: done, total: total));
          }
        },
      );
    } catch (e) {
      debugPrint('Lỗi quét nhạc: $e');
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _scanProgress = null;
    });
    if (result == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Quét nhạc thất bại')));
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    if (result.added.isNotEmpty) {
      ref.read(libraryProvider.notifier).addSongs(result.added);
      messenger.showSnackBar(
          SnackBar(content: Text('Tìm thấy ${result.added.length} bài mới')));
    } else {
      messenger.showSnackBar(
          const SnackBar(content: Text('Không tìm thấy bài nào mới')));
    }
    if (result.missing.isNotEmpty) {
      final removed =
          await confirmAndRemoveMissing(context, ref, _repo, result.missing);
      if (removed > 0 && mounted) {
        messenger.showSnackBar(SnackBar(
            content: Text('Đã gỡ $removed bài mất file khỏi thư viện')));
      }
    }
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
      builder: (_) =>
          _RemoveSongDialog(title: song.title, canDeleteFile: canDeleteFile),
    );
    if (result == null || !mounted) return;

    await removeSongFromLibrary(ref, _repo, song,
        deleteFile: result.deleteFile && canDeleteFile);
  }

  Future<void> _playSong(List<Song> songs, int index) async {
    final result =
        await ref.read(playerProvider.notifier).playSong(songs, index);
    if (!mounted) return;
    if (!showPlayFeedback(context, result)) return;
    if (MediaQuery.sizeOf(context).width >= 800) return;
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const NowPlayingScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final allSongs = ref.watch(libraryProvider);
    final sortMode = ref.read(libraryProvider.notifier).sortMode;
    if (!identical(_foldCacheFor, allSongs)) {
      _foldCache.clear();
      _foldCacheFor = allSongs;
      _artistGroups = groupByArtist(allSongs);
      _albumGroups = groupByAlbum(allSongs);
    }
    final songs = filterSongs(allSongs, _search, _foldCache);
    final artists = filterGroups(_artistGroups, _search);
    final albums = filterGroups(_albumGroups, _search);
    // Chỉ rebuild khi đổi bài/trạng thái phát, không theo vị trí.
    final playingId = ref.watch(
        playerProvider.select((s) => s.isPlaying ? s.currentSong?.id : null));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Thư viện'),
        bottom: TabBar(
          controller: _tabCtrl,
          indicatorColor: const Color(0xFF1DB954),
          labelColor: const Color(0xFF1DB954),
          unselectedLabelColor: Colors.white54,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: const [
            Tab(text: 'Bài hát'),
            Tab(text: 'Nghệ sĩ'),
            Tab(text: 'Album'),
            Tab(text: 'Playlist'),
          ],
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
                child: SizedBox(
                    width: 20,
                    height: 20,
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
                tooltip: isDesktopPlatform ? 'Quét thư mục nhạc' : 'Quét nhạc',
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
          if (_scanProgress != null) _ScanProgressBar(progress: _scanProgress!),
          // Ô tìm kiếm cho tab Bài hát/Nghệ sĩ/Album (không có ở Playlist)
          AnimatedBuilder(
            animation: _tabCtrl,
            builder: (_, __) => _tabCtrl.index < 3
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _search = v),
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: switch (_tabCtrl.index) {
                          1 => 'Tìm nghệ sĩ...',
                          2 => 'Tìm album...',
                          _ => 'Tìm bài hát, nghệ sĩ, album...',
                        },
                        hintStyle: const TextStyle(color: Colors.white38),
                        prefixIcon:
                            const Icon(Icons.search, color: Colors.white38),
                        suffixIcon: _search.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear,
                                    color: Colors.white38),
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
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 10),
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

                // ── Artists tab ────────────────────────────────────────────
                _GroupList(
                    groups: artists,
                    byArtist: true,
                    icon: Icons.person,
                    empty: _search.isEmpty
                        ? 'Chưa có nghệ sĩ nào'
                        : 'Không tìm thấy nghệ sĩ'),

                // ── Albums tab ─────────────────────────────────────────────
                _GroupList(
                    groups: albums,
                    byArtist: false,
                    icon: Icons.album,
                    empty: _search.isEmpty
                        ? 'Chưa có album nào'
                        : 'Không tìm thấy album'),

                // ── Playlist tab ───────────────────────────────────────────
                const SingleChildScrollView(child: PlaylistScreen()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  PopupMenuItem<SortMode> _sortItem(
          SortMode mode, String label, SortMode current) =>
      PopupMenuItem(
        value: mode,
        child: Row(children: [
          Icon(
              current == mode
                  ? Icons.radio_button_checked
                  : Icons.radio_button_off,
              color: const Color(0xFF1DB954),
              size: 18),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(color: Colors.white)),
        ]),
      );
}

class _GroupList extends StatelessWidget {
  const _GroupList({
    required this.groups,
    required this.byArtist,
    required this.icon,
    required this.empty,
  });
  final List<SongGroup> groups;
  final bool byArtist;
  final IconData icon;
  final String empty;

  @override
  Widget build(BuildContext context) {
    if (groups.isEmpty) {
      return Center(
          child: Text(empty, style: const TextStyle(color: Colors.white38)));
    }
    return ListView.builder(
      itemCount: groups.length,
      itemBuilder: (ctx, i) {
        final g = groups[i];
        return ListTile(
          leading: ClipRRect(
            borderRadius: BorderRadius.circular(byArtist ? 24 : 6),
            child: SizedBox(
              width: 48,
              height: 48,
              child: g.artworkPath == null
                  ? Container(
                      color: const Color(0xFF282828),
                      child: Icon(icon, color: Colors.white38))
                  : Image.file(File(g.artworkPath!),
                      fit: BoxFit.cover,
                      cacheWidth: 120,
                      errorBuilder: (_, __, ___) => Container(
                          color: const Color(0xFF282828),
                          child: Icon(icon, color: Colors.white38))),
            ),
          ),
          title: Text(g.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white)),
          subtitle: Text('${g.songs.length} bài',
              style: const TextStyle(color: Colors.white54, fontSize: 12)),
          onTap: () => Navigator.of(ctx).push(MaterialPageRoute(
              builder: (_) => SongGroupScreen(group: g, byArtist: byArtist))),
        );
      },
    );
  }
}

class _ScanProgressBar extends StatelessWidget {
  const _ScanProgressBar({required this.progress});
  final ({int done, int total}) progress;

  @override
  Widget build(BuildContext context) {
    final total = progress.total;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            total == 0 ? 'Đang quét...' : 'Đang quét ${progress.done}/$total',
            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: total == 0 ? null : progress.done / total,
            backgroundColor: Colors.white12,
            valueColor: const AlwaysStoppedAnimation(Color(0xFF1DB954)),
          ),
        ],
      ),
    );
  }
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
            label: Text(
                isDesktopPlatform ? 'Quét thư mục nhạc' : 'Quét toàn bộ máy',
                style: const TextStyle(color: Colors.white54)),
          ),
        ],
      ),
    );
  }
}
