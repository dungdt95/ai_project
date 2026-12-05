import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../data/youtube_repo.dart' show YoutubeRepo, friendlyYoutubeErrorMessage;
import '../data/ytdlp_service.dart';
import '../domain/youtube_link.dart';
import 'download_notifier.dart';
import 'widgets/ai_recommend_sheet.dart';
import 'widgets/video_result_tile.dart';
import 'widgets/download_list.dart';

class YoutubeScreen extends ConsumerStatefulWidget {
  const YoutubeScreen({super.key});

  @override
  ConsumerState<YoutubeScreen> createState() => _YoutubeScreenState();
}

class _YoutubeScreenState extends ConsumerState<YoutubeScreen> {
  final _repo = YoutubeRepo();
  final _ytdlp = YtDlpService();
  final _searchCtrl = TextEditingController();

  List<Video> _results = [];
  bool _loading = false;
  bool _updatingCore = false;
  String? _error;
  bool _isPlaylistResult = false;
  static const _playlistLimit = 200;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _repo.dispose();
    super.dispose();
  }

  Future<void> _updateCore() async {
    if (_updatingCore) return;
    setState(() => _updatingCore = true);
    String message;
    try {
      final status = await _ytdlp.update();
      final version = await _ytdlp.version();
      message = status == 'DONE'
          ? 'Đã cập nhật yt-dlp lên $version'
          : 'yt-dlp đã là bản mới nhất ($version)';
    } catch (e) {
      debugPrint('Cập nhật yt-dlp lỗi: $e');
      message = 'Không cập nhật được yt-dlp: ${friendlyYoutubeErrorMessage(e)}';
    }
    if (!mounted) return;
    setState(() => _updatingCore = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _search(String query) async {
    query = query.trim();
    if (query.isEmpty) return;

    setState(() { _loading = true; _error = null; _isPlaylistResult = false; });

    try {
      final link = parseYoutubeLink(query);
      if (link != null) {
        await _openLink(link, query);
      } else if (query.contains('youtube.com') || query.contains('youtu.be')) {
        final video = await _repo.getVideo(query);
        if (!mounted) return;
        setState(() { _results = video != null ? [video] : []; });
      } else {
        final results = await _repo.search(query);
        if (!mounted) return;
        setState(() { _results = results; });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = friendlyYoutubeErrorMessage(e); });
    } finally {
      if (mounted) setState(() { _loading = false; });
    }
  }

  Future<void> _openLink(YoutubeLink link, String query) async {
    if (link.isPlaylistOnly) {
      if (link.isMix) {
        setState(() {
          _results = [];
          _error = 'Đây là mix tự động của YouTube, không có danh sách cố định. '
              'Hãy dán link của một video cụ thể.';
        });
        return;
      }
      final videos = await _repo.getPlaylistVideos(link.playlistId!, limit: _playlistLimit);
      if (!mounted) return;
      setState(() {
        _results = videos;
        _isPlaylistResult = videos.isNotEmpty;
        if (videos.isEmpty) _error = 'Playlist trống hoặc không truy cập được.';
      });
      return;
    }

    final video = await _repo.getVideo(query);
    if (!mounted) return;
    setState(() { _results = video != null ? [video] : []; });
    // Mix RD chỉ tải 1 bài như cũ.
    if (video == null || !link.hasRealPlaylist) return;

    final List<Video> videos;
    try {
      videos = await _repo.getPlaylistVideos(link.playlistId!, limit: _playlistLimit);
    } catch (e) {
      debugPrint('Không lấy được playlist: $e');
      return;
    }
    if (!mounted || videos.length < 2) return;
    final all = await _askPlaylistChoice(videos.length);
    if (all != true || !mounted) return;
    setState(() { _results = videos; _isPlaylistResult = true; });
    _downloadAll(videos);
  }

  Future<bool?> _askPlaylistChoice(int count) {
    final label = count >= _playlistLimit ? '$_playlistLimit bài đầu' : '$count bài';
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Link có kèm playlist'),
        content: const Text('Bạn muốn tải chỉ bài này hay cả playlist?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Chỉ bài này')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Cả playlist ($label)')),
        ],
      ),
    );
  }

  void _downloadAll(List<Video> videos) {
    final added = ref.read(downloadProvider.notifier).enqueueAll(videos);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(added == 0
          ? 'Các bài này đã có trong thư viện hoặc đang tải'
          : 'Đã xếp hàng $added bài, sẽ tải lần lượt'),
    ));
  }

  Future<void> _openAiRecommend() async {
    final query = await showAiRecommendSheet(context);
    if (query == null || query.trim().isEmpty || !mounted) return;
    _searchCtrl.text = query;
    await _search(query);
  }

  @override
  Widget build(BuildContext context) {
    final downloads = ref.watch(downloadProvider);
    final saved = ref.watch(savedDownloadsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('YouTube'),
        actions: [
          IconButton(
            tooltip: 'Gợi ý bài hát bằng AI',
            icon: const Icon(Icons.auto_awesome, color: Colors.amber),
            onPressed: _openAiRecommend,
          ),
          if (_ytdlp.isSupported)
            _updatingCore
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Color(0xFF1DB954)),
                    ),
                  )
                : PopupMenuButton<String>(
                    onSelected: (_) => _updateCore(),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'update',
                        child: Text('Cập nhật lõi tải (yt-dlp)'),
                      ),
                    ],
                  ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: TextField(
              controller: _searchCtrl,
              style: const TextStyle(color: Colors.white),
              textInputAction: TextInputAction.search,
              onSubmitted: _search,
              decoration: InputDecoration(
                hintText: 'Tìm kiếm hoặc dán link YouTube...',
                hintStyle: const TextStyle(color: Colors.white38),
                prefixIcon: const Icon(Icons.search, color: Colors.white38),
                suffixIcon: _loading
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(width: 20, height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF1DB954))),
                      )
                    : _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.send, color: Color(0xFF1DB954)),
                            onPressed: () => _search(_searchCtrl.text),
                          )
                        : null,
                filled: true,
                fillColor: const Color(0xFF282828),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          // Bài còn dở từ lần mở app trước: hỏi, không tự tải.
          if (saved.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              padding: const EdgeInsets.fromLTRB(12, 10, 4, 6),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Còn ${saved.length} bài chưa tải xong từ lần trước',
                      style: const TextStyle(color: Colors.amber, fontSize: 13)),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Wrap(
                      children: [
                        TextButton(
                          onPressed: () =>
                              ref.read(downloadProvider.notifier).discardSaved(),
                          child: const Text('Bỏ', style: TextStyle(color: Colors.white54)),
                        ),
                        TextButton(
                          onPressed: () =>
                              ref.read(downloadProvider.notifier).resumeSaved(),
                          child: const Text('Tải tiếp',
                              style: TextStyle(
                                  color: Color(0xFF1DB954), fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

          // Active / completed downloads
          const DownloadList(),

          // Error message
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(_error!, style: const TextStyle(color: Colors.redAccent)),
            ),

          if (_isPlaylistResult)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Playlist · ${_results.length} bài',
                        style: const TextStyle(color: Colors.white54, fontSize: 12)),
                  ),
                  TextButton.icon(
                    onPressed: () => _downloadAll(_results),
                    icon: const Icon(Icons.download, size: 18),
                    label: const Text('Tải tất cả'),
                  ),
                ],
              ),
            ),

          // Search results
          Expanded(
            child: _results.isEmpty && !_loading
                ? const _EmptyHint()
                : ListView.builder(
                    itemCount: _results.length,
                    itemBuilder: (ctx, i) {
                      final video = _results[i];
                      final task = downloads[video.id.value];
                      return VideoResultTile(
                        video: video,
                        task: task,
                        onDownload: () =>
                            ref.read(downloadProvider.notifier).startDownload(video),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.play_circle_outline, size: 72, color: Colors.white12),
          SizedBox(height: 16),
          Text('Tìm bài hát trên YouTube',
              style: TextStyle(color: Colors.white38, fontSize: 15)),
          SizedBox(height: 8),
          Text('Hoặc dán link video để tải về',
              style: TextStyle(color: Colors.white24, fontSize: 13)),
        ],
      ),
    );
  }
}
