import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/logic/quiz_generator.dart';
import '../../domain/models/quiz_models.dart';
import '../../domain/models/video_topic.dart';
import '../common/message_view.dart';
import 'games/balloon_pop_game.dart';
import 'games/feed_momo_game.dart';
import 'games/memory_match_game.dart';
import 'games/tap_find_game.dart';
import 'quiz_providers.dart';
import 'result_args.dart';

/// Đổi tham số `game` của route thành chế độ phiên (không hợp lệ → trộn).
QuizMode quizModeFromParam(String? game) {
  for (final t in GameType.values) {
    if (t.name == game) return QuizMode.single(t);
  }
  return const QuizMode.mixed();
}

class GameSessionScreen extends ConsumerWidget {
  const GameSessionScreen({super.key, required this.topicId, this.gameParam});

  final String topicId;
  final String? gameParam;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(topicsProvider);
    return Scaffold(
      body: SafeArea(
        child: catalog.when(
          skipLoadingOnReload: true,
          loading: () =>
              const Center(child: CircularProgressIndicator(strokeWidth: 6)),
          error: (e, _) {
            debugPrint('Lỗi tải chủ đề: $e');
            return MessageView(
              title: 'Ôi, có lỗi rồi!',
              message: 'Momo chưa mở được trò chơi này.',
              actions: [
                FilledButton.icon(
                  onPressed: () => ref.invalidate(topicsProvider),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Thử lại'),
                ),
                const _BackButton(),
              ],
            );
          },
          data: (data) {
            final topic = data.topics.where((t) => t.id == topicId).firstOrNull;
            if (topic == null) {
              return const MessageView(
                title: 'Không tìm thấy chủ đề',
                message: 'Chủ đề này không còn nữa. Mình về trang chủ nhé!',
                actions: [_BackButton()],
              );
            }
            if (topic.words.length < QuizGenerator.memoryPairs) {
              return const MessageView(
                title: 'Chủ đề này chưa đủ từ',
                message: 'Cần ít nhất 3 từ để chơi game. Mình quay lại nhé!',
                actions: [_BackButton()],
              );
            }
            return _SessionBody(
              key: ValueKey('session_${topic.id}_$gameParam'),
              topic: topic,
              gameParam: gameParam,
            );
          },
        ),
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton();

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    key: const Key('session_error_back'),
    onPressed: () => context.canPop() ? context.pop() : context.go('/'),
    icon: const Icon(Icons.arrow_back_rounded),
    label: const Text('Quay lại'),
  );
}

class _SessionBody extends ConsumerStatefulWidget {
  const _SessionBody({super.key, required this.topic, this.gameParam});

  final VideoTopic topic;
  final String? gameParam;

  @override
  ConsumerState<_SessionBody> createState() => _SessionBodyState();
}

class _SessionBodyState extends ConsumerState<_SessionBody> {
  late final List<QuizRound> _rounds;
  final List<RoundOutcome> _outcomes = [];
  int _index = 0;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _rounds = QuizGenerator(
      random: ref.read(quizRandomProvider),
    ).generate(widget.topic.words, mode: quizModeFromParam(widget.gameParam));
  }

  Future<void> _confirmExit() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('exit_dialog'),
        title: const Text('Thoát game?'),
        content: const Text('Kết quả lần chơi này sẽ không được lưu.'),
        actions: [
          TextButton(
            key: const Key('exit_stay'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Chơi tiếp'),
          ),
          FilledButton(
            key: const Key('exit_leave'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Thoát'),
          ),
        ],
      ),
    );
    if (leave != true || !mounted) return;
    unawaited(ref.read(audioServiceProvider).stop());
    context.canPop()
        ? context.pop()
        : context.go('/topic/${Uri.encodeComponent(widget.topic.id)}');
  }

  TopicWord? get _speakTarget => _rounds[_index].target;

  void _replay() {
    final audio = ref.read(audioServiceProvider);
    final word = _speakTarget;
    if (word == null) {
      unawaited(audio.playInstruction('memory_intro'));
      return;
    }
    final source = ref
        .read(mediaResolverProvider)
        .wordAudio(widget.topic, word);
    unawaited(audio.speakWord(word, source));
  }

  void _onRoundDone(RoundOutcome outcome) {
    if (_saving) return;
    _outcomes.add(outcome);
    if (_index + 1 < _rounds.length) {
      setState(() => _index++);
    } else {
      unawaited(_finish());
    }
  }

  Future<void> _finish() async {
    setState(() => _saving = true);
    final result = QuizGenerator.summarize(_outcomes);
    final topic = widget.topic;
    String? sticker;
    var failed = false;
    try {
      final storage = await ref.read(progressStorageProvider.future);
      sticker = await storage.recordSession(
        topic.id,
        result.stars,
        topic.stickers,
      );
    } catch (e) {
      debugPrint('Không lưu được tiến độ: $e');
      failed = true;
    }
    if (!mounted) return;
    bumpDataVersion(ref);
    final game = widget.gameParam;
    final query = game == null ? '' : '?game=${Uri.encodeQueryComponent(game)}';
    context.pushReplacement(
      '/topic/${Uri.encodeComponent(topic.id)}/result$query',
      extra: ResultArgs(
        result: result,
        newSticker: sticker,
        saveFailed: failed,
      ),
    );
  }

  Widget _gameFor(QuizRound round) {
    final topic = widget.topic;
    final resolver = ref.read(mediaResolverProvider);
    final audio = ref.read(audioServiceProvider);
    return switch (round.type) {
      GameType.tapFind => TapFindGame(
        round: round,
        topic: topic,
        resolver: resolver,
        audio: audio,
        onDone: _onRoundDone,
      ),
      GameType.balloonPop => BalloonPopGame(
        round: round,
        topic: topic,
        resolver: resolver,
        audio: audio,
        onDone: _onRoundDone,
      ),
      GameType.feedMomo => FeedMomoGame(
        round: round,
        topic: topic,
        resolver: resolver,
        audio: audio,
        onDone: _onRoundDone,
      ),
      GameType.memoryMatch => MemoryMatchGame(
        round: round,
        topic: topic,
        resolver: resolver,
        audio: audio,
        onDone: _onRoundDone,
        random: ref.read(quizRandomProvider),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    if (_saving) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 6));
    }
    final round = _rounds[_index];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_confirmExit());
      },
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
            child: Row(
              children: [
                IconButton.filledTonal(
                  key: const Key('session_exit'),
                  iconSize: 32,
                  style: IconButton.styleFrom(
                    minimumSize: const Size.square(64),
                  ),
                  tooltip: 'Thoát',
                  onPressed: _confirmExit,
                  icon: const Icon(Icons.close_rounded),
                ),
                Expanded(
                  child: _RoundDots(index: _index, total: _rounds.length),
                ),
                IconButton.filled(
                  key: const Key('session_speaker'),
                  iconSize: 36,
                  style: IconButton.styleFrom(
                    minimumSize: const Size.square(64),
                    backgroundColor: AppColors.orange,
                    foregroundColor: Colors.white,
                  ),
                  tooltip: 'Nghe lại',
                  onPressed: _replay,
                  icon: const Icon(Icons.volume_up_rounded),
                ),
              ],
            ),
          ),
          Expanded(
            child: Animate(
              key: ValueKey('round_$_index'),
              effects: [
                FadeEffect(duration: 250.ms),
                SlideEffect(
                  begin: const Offset(0.15, 0),
                  end: Offset.zero,
                  duration: 250.ms,
                ),
              ],
              child: KeyedSubtree(
                key: ValueKey('game_round_$_index'),
                child: _gameFor(round),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Thanh tiến độ: mỗi vòng một ngôi sao (xong = vàng, hiện tại = to hơn).
class _RoundDots extends StatelessWidget {
  const _RoundDots({required this.index, required this.total});

  final int index;
  final int total;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Vòng ${index + 1} trên $total',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          key: const Key('session_progress'),
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < total; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Icon(
                  i < index ? Icons.star_rounded : Icons.star_outline_rounded,
                  size: i == index ? 40 : 30,
                  color: i < index
                      ? AppColors.yellow
                      : i == index
                      ? scheme.primary
                      : scheme.outline,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
