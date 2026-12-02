import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../../../../core/audio/player_provider.dart';
import '../../domain/download_task.dart';
import '../preview_player.dart';

class VideoResultTile extends ConsumerWidget {
  const VideoResultTile({
    super.key,
    required this.video,
    required this.task,
    required this.onDownload,
  });

  final Video video;
  final DownloadTask? task;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // select ra bool để chỉ rebuild khi trạng thái "đã có" của video này đổi.
    final inLibrary = ref.watch(
        libraryProvider.select((songs) => songs.any((s) => s.id == video.id.value)));
    final isDownloading = task?.status == DownloadStatus.downloading;
    final isDone = task?.status == DownloadStatus.done || inLibrary;

    return ListTile(
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: CachedNetworkImage(
          imageUrl: video.thumbnails.lowResUrl,
          width: 64, height: 48,
          fit: BoxFit.cover,
          placeholder: (_, __) => Container(
            color: const Color(0xFF333333),
            child: const Icon(Icons.music_video, color: Colors.white24),
          ),
          errorWidget: (_, __, ___) => Container(
            color: const Color(0xFF333333),
            child: const Icon(Icons.music_video, color: Colors.white24),
          ),
        ),
      ),
      title: Text(
        video.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Colors.white, fontSize: 13),
      ),
      subtitle: Text(
        '${video.author}  ·  ${_fmtDuration(video.duration)}',
        style: const TextStyle(color: Colors.white54, fontSize: 11),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PreviewButton(video: video),
          _TrailingButton(
            task: task,
            isDownloading: isDownloading,
            isDone: isDone,
            onDownload: onDownload,
          ),
        ],
      ),
    );
  }

  String _fmtDuration(Duration? d) {
    if (d == null) return '';
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

/// Nút nghe thử: ▶ (rảnh) → spinner (đang tải luồng) → ■ (đang phát, bấm để dừng).
class _PreviewButton extends ConsumerWidget {
  const _PreviewButton({required this.video});
  final Video video;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = video.id.value;
    final loading = ref.watch(previewPlayerProvider
        .select((s) => s.videoId == id && s.loading));
    final playing = ref.watch(previewPlayerProvider
        .select((s) => s.videoId == id && !s.loading));

    if (loading) {
      return const SizedBox(
        width: 40,
        height: 40,
        child: Padding(
          padding: EdgeInsets.all(10),
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white70),
        ),
      );
    }
    return IconButton(
      tooltip: playing ? 'Dừng nghe thử' : 'Nghe thử',
      icon: Icon(playing ? Icons.stop_circle_outlined : Icons.play_circle_outline,
          color: Colors.white70),
      onPressed: () async {
        final messenger = ScaffoldMessenger.of(context);
        final error = await ref.read(previewPlayerProvider.notifier).toggle(video);
        if (error != null) {
          messenger.showSnackBar(SnackBar(content: Text(error)));
        }
      },
    );
  }
}

class _TrailingButton extends StatelessWidget {
  const _TrailingButton({
    this.task,
    required this.isDownloading,
    required this.isDone,
    required this.onDownload,
  });

  final DownloadTask? task;
  final bool isDownloading;
  final bool isDone;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    if (isDone) {
      return const Icon(Icons.check_circle, color: Color(0xFF1DB954), size: 28);
    }
    if (isDownloading) {
      return SizedBox(
        width: 28, height: 28,
        child: Stack(
          alignment: Alignment.center,
          children: [
            CircularProgressIndicator(
              value: task!.progress,
              strokeWidth: 2.5,
              backgroundColor: Colors.white24,
              valueColor: const AlwaysStoppedAnimation(Color(0xFF1DB954)),
            ),
            Text(
              '${(task!.progress * 100).toInt()}%',
              style: const TextStyle(color: Colors.white, fontSize: 8),
            ),
          ],
        ),
      );
    }
    if (task?.status == DownloadStatus.queued) {
      return const Padding(
        padding: EdgeInsets.all(8),
        child: Icon(Icons.schedule, color: Colors.white38, size: 24),
      );
    }
    return IconButton(
      icon: const Icon(Icons.download, color: Color(0xFF1DB954)),
      onPressed: onDownload,
    );
  }
}
