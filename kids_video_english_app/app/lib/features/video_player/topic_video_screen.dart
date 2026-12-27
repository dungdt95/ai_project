import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../domain/logic/video_progress_policy.dart';
import '../../domain/models/video_topic.dart';
import '../../services/screen_awake.dart';
import '../../services/video_player_gateway.dart';
import '../common/message_view.dart';
import 'video_controls.dart';

/// Màn xem video chủ đề: toàn màn hình, cho xoay ngang, nút lớn cho bé.
class TopicVideoScreen extends ConsumerWidget {
  const TopicVideoScreen({super.key, required this.topicId});

  final String topicId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(topicsProvider);
    return catalog.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator(strokeWidth: 6)),
      ),
      error: (e, _) {
        debugPrint('Lỗi tải chủ đề: $e');
        return Scaffold(
          body: SafeArea(
            child: MessageView(
              title: 'Ôi, có lỗi rồi!',
              message: 'Momo chưa mở được chủ đề này.',
              actions: [
                FilledButton.icon(
                  onPressed: () => ref.invalidate(topicsProvider),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Thử lại'),
                ),
                const BackToHubButton(topicId: null),
              ],
            ),
          ),
        );
      },
      data: (data) {
        final topic = data.topics.where((t) => t.id == topicId).firstOrNull;
        if (topic == null) {
          return const Scaffold(
            body: SafeArea(
              child: MessageView(
                title: 'Không tìm thấy chủ đề',
                message: 'Chủ đề này không còn nữa. Mình về trang chủ nhé!',
                actions: [BackToHubButton(topicId: null)],
              ),
            ),
          );
        }
        final source = ref.read(mediaResolverProvider).video(topic);
        if (source == null) return NoVideoView(topicId: topic.id);
        return _VideoBody(
          key: ValueKey(topic.id),
          topic: topic,
          source: source,
        );
      },
    );
  }
}

class _VideoBody extends ConsumerStatefulWidget {
  const _VideoBody({super.key, required this.topic, required this.source});

  final VideoTopic topic;
  final MediaSource source;

  @override
  ConsumerState<_VideoBody> createState() => _VideoBodyState();
}

class _VideoBodyState extends ConsumerState<_VideoBody> {
  static const _hideDelay = Duration(seconds: 3);
  static const _rewind = Duration(seconds: 10);

  late final VideoPlayerGateway _gateway;
  late final AppLifecycleListener _lifecycle;
  late final ProviderContainer _container;
  late final ScreenAwake _screenAwake;
  bool _awake = false;
  Timer? _hideTimer;
  bool _failed = false;
  bool _controlsVisible = true;
  bool _watchedMarked = false;

  @override
  void initState() {
    super.initState();
    _container = ProviderScope.containerOf(context, listen: false);
    _screenAwake = ref.read(screenAwakeProvider);
    _gateway = ref.read(videoPlayerGatewayFactoryProvider)(widget.source);
    _gateway.state.addListener(_onState);
    _lifecycle = AppLifecycleListener(
      onStateChange: (s) {
        if (s != AppLifecycleState.resumed) {
          _setAwake(false);
          unawaited(_gateway.pause());
        }
      },
    );
    unawaited(SystemChrome.setPreferredOrientations(DeviceOrientation.values));
    unawaited(
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
    );
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      await _gateway.initialize();
      if (!mounted) return;
      await _gateway.play();
      if (!mounted) return;
      _scheduleHide();
    } catch (e) {
      debugPrint('Lỗi mở video: $e');
      if (mounted) _fail();
    }
  }

  /// Chuyển sang màn fallback và trả hướng/giao diện hệ thống về mặc định ngay.
  void _fail() {
    if (_failed) return;
    _hideTimer?.cancel();
    _setAwake(false);
    _restoreSystemUi();
    setState(() => _failed = true);
  }

  void _restoreSystemUi() {
    unawaited(
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]),
    );
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  }

  /// Chỉ gọi dịch vụ khi trạng thái giữ sáng thật sự đổi.
  void _setAwake(bool value) {
    if (_awake == value) return;
    _awake = value;
    unawaited(value ? _screenAwake.enable() : _screenAwake.disable());
  }

  void _onState() {
    if (!mounted) return;
    final s = _gateway.state.value;
    _setAwake(!_failed && !s.hasError && s.isPlaying && !s.isCompleted);
    if (s.hasError && !_failed) {
      _fail();
      return;
    }
    if (!_watchedMarked &&
        VideoProgressPolicy.isWatched(
          position: s.position,
          duration: s.duration,
          completed: s.isCompleted,
        )) {
      _watchedMarked = true;
      unawaited(_markWatched());
    }
  }

  /// Dùng container đã lưu: ghi xong vẫn làm mới tiến độ dù màn đã đóng.
  Future<void> _markWatched() async {
    final id = widget.topic.id;
    final container = _container;
    try {
      final storage = await container.read(progressStorageProvider.future);
      await storage.markVideoWatched(id);
      container.invalidate(allProgressProvider);
    } catch (e) {
      debugPrint('Không lưu được tiến độ video: $e');
    }
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (!_gateway.isPlaying) return;
    _hideTimer = Timer(_hideDelay, () {
      if (mounted && _gateway.isPlaying) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) _scheduleHide();
  }

  void _touch() {
    if (!_controlsVisible) setState(() => _controlsVisible = true);
    _scheduleHide();
  }

  Future<void> _togglePlay() async {
    _touch();
    if (_gateway.isPlaying) {
      _hideTimer?.cancel();
      await _gateway.pause();
    } else {
      await _gateway.play();
      if (mounted) _scheduleHide();
    }
  }

  Future<void> _rewind10() async {
    _touch();
    final target = _gateway.position - _rewind;
    await _gateway.seekTo(target < Duration.zero ? Duration.zero : target);
  }

  Future<void> _restart() async {
    _touch();
    await _gateway.seekTo(Duration.zero);
    await _gateway.play();
    if (mounted) _scheduleHide();
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/topic/${widget.topic.id}');
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _lifecycle.dispose();
    _gateway.state.removeListener(_onState);
    _setAwake(false);
    unawaited(_gateway.dispose());
    _restoreSystemUi();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return NoVideoView(topicId: widget.topic.id);
    return Scaffold(
      backgroundColor: Colors.black,
      body: ValueListenableBuilder<VideoSnapshot>(
        valueListenable: _gateway.state,
        builder: (context, s, _) {
          final showControls = _controlsVisible || !s.isPlaying;
          return Stack(
            fit: StackFit.expand,
            children: [
              if (s.isInitialized)
                Center(
                  child: AspectRatio(
                    aspectRatio: s.aspectRatio,
                    child: _gateway.buildView(),
                  ),
                )
              else
                const Center(child: CircularProgressIndicator(strokeWidth: 6)),
              GestureDetector(
                key: const Key('video_tap_area'),
                behavior: HitTestBehavior.opaque,
                onTap: _toggleControls,
              ),
              if (s.isCompleted)
                CompletedOverlay(
                  onPlayGame: () =>
                      context.pushReplacement('/topic/${widget.topic.id}/play'),
                  onReplay: _restart,
                )
              else
                AnimatedOpacity(
                  key: const Key('controls_opacity'),
                  opacity: showControls ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: IgnorePointer(
                    ignoring: !showControls,
                    child: VideoControls(
                      isPlaying: s.isPlaying,
                      onBack: _back,
                      onRewind: _rewind10,
                      onTogglePlay: _togglePlay,
                      onRestart: _restart,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
