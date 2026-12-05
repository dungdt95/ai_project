import 'dart:async';
import 'dart:math';

import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../domain/models/video_topic.dart';
import '../common/message_view.dart';
import 'quiz_providers.dart';
import 'result_args.dart';

class ResultCelebrateScreen extends ConsumerStatefulWidget {
  const ResultCelebrateScreen({
    super.key,
    required this.topicId,
    this.args,
    this.gameParam,
  });

  final String topicId;

  /// Null khi mở thẳng route kết quả (không qua màn chơi).
  final ResultArgs? args;
  final String? gameParam;

  @override
  ConsumerState<ResultCelebrateScreen> createState() =>
      _ResultCelebrateScreenState();
}

class _ResultCelebrateScreenState extends ConsumerState<ResultCelebrateScreen> {
  late final ConfettiController _confetti;

  String get _id => Uri.encodeComponent(widget.topicId);

  @override
  void initState() {
    super.initState();
    _confetti = ConfettiController(duration: const Duration(seconds: 3));
    if (widget.args != null) {
      final audio = ref.read(audioServiceProvider);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _confetti.play();
        unawaited(audio.celebrate());
      });
    }
  }

  @override
  void dispose() {
    _confetti.dispose();
    super.dispose();
  }

  void _replay() {
    final game = widget.gameParam;
    final query = game == null ? '' : '?game=${Uri.encodeQueryComponent(game)}';
    context.pushReplacement('/topic/$_id/play$query');
  }

  void _backToTopic() => context.go('/topic/$_id');

  @override
  Widget build(BuildContext context) {
    final args = widget.args;
    return Scaffold(
      body: SafeArea(
        child: args == null
            ? MessageView(
                title: 'Chưa có kết quả nào',
                message: 'Mình chơi một ván rồi xem sao nhé!',
                momoAsset: 'assets/images/common/momo_wave.png',
                actions: [
                  FilledButton.icon(
                    key: const Key('result_replay'),
                    onPressed: _replay,
                    icon: const Icon(Icons.sports_esports_rounded),
                    label: const Text('Chơi game'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('result_back'),
                    onPressed: _backToTopic,
                    icon: const Icon(Icons.home_rounded),
                    label: const Text('Về chủ đề'),
                  ),
                ],
              )
            : Stack(
                children: [
                  _ResultBody(
                    args: args,
                    topicId: widget.topicId,
                    onReplay: _replay,
                    onBack: _backToTopic,
                  ),
                  Align(
                    alignment: Alignment.topCenter,
                    child: ConfettiWidget(
                      confettiController: _confetti,
                      blastDirection: pi / 2,
                      emissionFrequency: 0.06,
                      numberOfParticles: 12,
                      maxBlastForce: 20,
                      minBlastForce: 6,
                      gravity: 0.15,
                      shouldLoop: false,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _ResultBody extends ConsumerWidget {
  const _ResultBody({
    required this.args,
    required this.topicId,
    required this.onReplay,
    required this.onBack,
  });

  final ResultArgs args;
  final String topicId;
  final VoidCallback onReplay;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final topic = ref
        .watch(topicsProvider)
        .asData
        ?.value
        .topics
        .where((t) => t.id == topicId)
        .firstOrNull;
    final stars = args.result.stars.clamp(1, 3);

    final header = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          'assets/images/common/momo_cheer.png',
          key: const Key('result_momo'),
          height: 110,
          errorBuilder: (_, _, _) =>
              const Icon(Icons.pets, size: 80, color: AppColors.orange),
        ).animate().slideY(begin: 0.3, end: 0, duration: 400.ms),
        const SizedBox(height: 8),
        _BigStars(stars: stars),
        const SizedBox(height: 8),
        Text(
          switch (stars) {
            3 => 'Giỏi quá!',
            2 => 'Tuyệt vời!',
            _ => 'Cố lên nào!',
          },
          key: const Key('result_title'),
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(fontWeight: FontWeight.w900),
        ),
        Text(
          'Đúng ngay ${args.result.firstTryCount}/${args.result.total} câu',
          key: const Key('result_summary'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ],
    );

    final reward = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _StickerView(args: args, topic: topic),
        const SizedBox(height: 16),
        _Buttons(onReplay: onReplay, onBack: onBack),
      ],
    );

    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth > box.maxHeight * 1.2;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight - 32),
            child: Center(
              child: wide
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Expanded(child: header),
                        const SizedBox(width: 16),
                        Expanded(child: reward),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [header, const SizedBox(height: 16), reward],
                    ),
            ),
          ),
        );
      },
    );
  }
}

class _BigStars extends StatelessWidget {
  const _BigStars({required this.stars});

  final int stars;

  @override
  Widget build(BuildContext context) {
    final off = Theme.of(context).colorScheme.outline;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++)
            i < stars
                ? Icon(
                        Icons.star_rounded,
                        key: ValueKey('star_lit_$i'),
                        size: 84,
                        color: AppColors.yellow,
                      )
                      .animate(delay: (350 * i).ms)
                      .scale(
                        begin: const Offset(0, 0),
                        end: const Offset(1, 1),
                        duration: 600.ms,
                        curve: Curves.elasticOut,
                      )
                : Icon(
                    Icons.star_outline_rounded,
                    key: ValueKey('star_off_$i'),
                    size: 84,
                    color: off,
                  ),
        ],
      ),
    );
  }
}

class _StickerView extends ConsumerWidget {
  const _StickerView({required this.args, required this.topic});

  final ResultArgs args;
  final VideoTopic? topic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final sticker = args.newSticker;
    if (sticker == null) {
      return Text(
        args.saveFailed
            ? 'Momo chưa lưu được kết quả, nhưng con chơi giỏi lắm!'
            : 'Con đã có đủ sticker rồi!',
        key: const Key('result_no_sticker'),
        textAlign: TextAlign.center,
        style: theme.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
        ),
      );
    }
    final resolver = ref.watch(mediaResolverProvider);
    final t = topic;
    final provider = t == null
        ? null
        : resolver.imageProvider(resolver.tryResolve(t, sticker));
    final fallback = Icon(
      Icons.emoji_events_rounded,
      size: 96,
      color: theme.colorScheme.primary,
    );
    return Column(
      key: const Key('result_sticker'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Sticker mới!',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
              width: 110,
              height: 110,
              child: provider == null
                  ? fallback
                  : Image(
                      image: provider,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => fallback,
                    ),
            )
            .animate(delay: 900.ms)
            .scale(
              begin: const Offset(0.2, 0.2),
              end: const Offset(1, 1),
              duration: 500.ms,
              curve: Curves.easeOutBack,
            ),
      ],
    );
  }
}

class _Buttons extends StatelessWidget {
  const _Buttons({required this.onReplay, required this.onBack});

  final VoidCallback onReplay;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 12,
      runSpacing: 12,
      children: [
        FilledButton.icon(
          key: const Key('result_replay'),
          onPressed: onReplay,
          icon: const Icon(Icons.replay_rounded, size: 30),
          label: const Text('Chơi lại'),
        ),
        FilledButton.tonalIcon(
          key: const Key('result_back'),
          onPressed: onBack,
          icon: const Icon(Icons.home_rounded, size: 30),
          label: const Text('Về chủ đề'),
        ),
      ],
    );
  }
}
