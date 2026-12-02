import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../data/youtube_repo.dart' show YoutubeRepo, friendlyYoutubeErrorMessage;
import '../data/ytdlp_service.dart';
import 'download_notifier.dart';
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

    setState(() { _loading = true; _error = null; });

    try {
      // Check if it's a YouTube URL
      final isUrl = query.contains('youtube.com') || query.contains('youtu.be');
      if (isUrl) {
        final video = await _repo.getVideo(query);
        setState(() { _results = video != null ? [video] : []; });
      } else {
        final results = await _repo.search(query);
        setState(() { _results = results; });
      }
    } catch (e) {
      setState(() { _error = friendlyYoutubeErrorMessage(e); });
    } finally {
      setState(() { _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final downloads = ref.watch(downloadProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('YouTube'),
        actions: [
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
          // Active / completed downloads
          const DownloadList(),

          // Error message
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(_error!, style: const TextStyle(color: Colors.redAccent)),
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
