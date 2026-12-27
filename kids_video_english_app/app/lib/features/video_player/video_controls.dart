import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../common/message_view.dart';

/// Kích thước tối thiểu nút cho bé (≥ 64dp).
const double kKidButtonSize = 72;

class _KidButton extends StatelessWidget {
  const _KidButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.large = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final size = large ? 88.0 : kKidButtonSize;
    return IconButton.filled(
      tooltip: label,
      onPressed: onPressed,
      icon: Icon(icon, size: size * 0.55),
      style: IconButton.styleFrom(
        minimumSize: Size.square(size),
        fixedSize: Size.square(size),
        backgroundColor: Colors.black54,
        foregroundColor: Colors.white,
      ),
    );
  }
}

/// Lớp nút điều khiển phủ lên video.
class VideoControls extends StatelessWidget {
  const VideoControls({
    super.key,
    required this.isPlaying,
    required this.onBack,
    required this.onRewind,
    required this.onTogglePlay,
    required this.onRestart,
  });

  final bool isPlaying;
  final VoidCallback onBack;
  final VoidCallback onRewind;
  final VoidCallback onTogglePlay;
  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Stack(
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: _KidButton(
                icon: Icons.arrow_back_rounded,
                label: 'Quay lại',
                onPressed: onBack,
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _KidButton(
                    icon: Icons.replay_10_rounded,
                    label: 'Tua lùi 10 giây',
                    onPressed: onRewind,
                  ),
                  const SizedBox(width: 16),
                  _KidButton(
                    icon: isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    label: isPlaying ? 'Tạm dừng' : 'Phát',
                    onPressed: onTogglePlay,
                    large: true,
                  ),
                  const SizedBox(width: 16),
                  _KidButton(
                    icon: Icons.restart_alt_rounded,
                    label: 'Xem lại từ đầu',
                    onPressed: onRestart,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Phủ lên khi video phát hết: Momo cổ vũ + nút chơi game.
class CompletedOverlay extends StatelessWidget {
  const CompletedOverlay({
    super.key,
    required this.onPlayGame,
    required this.onReplay,
  });

  final VoidCallback onPlayGame;
  final VoidCallback onReplay;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black87,
      child: SafeArea(
        child: MessageView(
          title: 'Giỏi quá! Bé xem xong rồi!',
          momoAsset: 'assets/images/common/momo_cheer.png',
          actions: [
            FilledButton.icon(
              onPressed: onPlayGame,
              style: FilledButton.styleFrom(
                minimumSize: const Size(240, 72),
                textStyle: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              icon: const Icon(Icons.sports_esports_rounded, size: 32),
              label: const Text('Chơi Game kiểm tra ngay!'),
            ),
            OutlinedButton.icon(
              onPressed: onReplay,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(160, 64),
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.restart_alt_rounded),
              label: const Text('Xem lại'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nút "Về" (hub nếu biết chủ đề, ngược lại trang chủ).
class BackToHubButton extends StatelessWidget {
  const BackToHubButton({super.key, required this.topicId});

  final String? topicId;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: () {
        if (topicId == null) {
          context.go('/');
        } else if (context.canPop()) {
          context.pop();
        } else {
          context.go('/topic/$topicId');
        }
      },
      style: OutlinedButton.styleFrom(minimumSize: const Size(160, 64)),
      icon: const Icon(Icons.arrow_back_rounded),
      label: Text(topicId == null ? 'Về trang chủ' : 'Quay lại'),
    );
  }
}

/// Màn thay thế khi chủ đề chưa có video hoặc video lỗi.
class NoVideoView extends StatelessWidget {
  const NoVideoView({super.key, required this.topicId});

  final String topicId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: MessageView(
          title: 'Chủ đề này chưa có video',
          message: 'Mình chơi game cùng Momo nhé!',
          momoAsset: 'assets/images/common/momo_wave.png',
          actions: [
            FilledButton.icon(
              onPressed: () => context.pushReplacement('/topic/$topicId/play'),
              style: FilledButton.styleFrom(minimumSize: const Size(240, 72)),
              icon: const Icon(Icons.sports_esports_rounded, size: 32),
              label: const Text('Chơi Game luôn'),
            ),
            BackToHubButton(topicId: topicId),
          ],
        ),
      ),
    );
  }
}
