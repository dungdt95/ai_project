import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/m6_providers.dart';
import '../../app/m9_providers.dart';
import '../achievements/achievement_notifier.dart';
import '../../app/providers.dart';
import '../../app/study_providers.dart';
import '../../core/clock.dart';
import '../../data/games/activity_repository.dart';
import '../../data/games/boss.dart';
import '../../data/mistakes/mistake_repository.dart';
import 'boss_play_view.dart';
import 'game_result_view.dart';

/// Đấu Boss (M9.5): đề 15 câu tất định cho một cụm 5 bài; đạt ≥ 80% là "chinh phục" cụm đó.
class BossScreen extends ConsumerStatefulWidget {
  const BossScreen({super.key, required this.packId, required this.index});

  final String packId;
  final int index;

  @override
  ConsumerState<BossScreen> createState() => _BossScreenState();
}

enum _Phase { intro, playing, result }

class _BossScreenState extends ConsumerState<BossScreen> {
  _Phase _phase = _Phase.intro;
  int _startMs = 0, _correct = 0, _total = 0;
  RecordOutcome? _outcome;

  BossKey get _key => (packId: widget.packId, index: widget.index);

  void _start() {
    setState(() {
      _startMs = ref.read(appEnvProvider).clock.nowMs();
      _phase = _Phase.playing;
    });
  }

  Future<void> _finished(BossCluster cluster, int correct, int total) async {
    final clock = ref.read(appEnvProvider).clock;
    final outcome = await ref
        .read(activityRepositoryProvider)
        .record(
          kind: ActivityKind.boss,
          scopeKey: cluster.scopeKey,
          score: correct,
          maxScore: total,
          durationMs: clock.nowMs() - _startMs,
        );
    if (bossPassed(correct, total)) ref.read(feedbackServiceProvider).sessionDone();
    ref.invalidate(bossStatusesProvider);
    if (mounted) {
      setState(() {
        _correct = correct;
        _total = total;
        _outcome = outcome;
        _phase = _Phase.result;
      });
      unawaited(checkAchievements(ref, context));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cluster = ref.watch(bossClusterProvider(_key));
    return Scaffold(
      appBar: AppBar(
        title: Text(cluster.asData?.value?.title == null ? 'Đấu Boss' : 'Boss · ${cluster.asData!.value!.title}'),
      ),
      body: cluster.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Không tải được Boss: $e')),
        data: (c) => c == null
            ? const Center(
                child: Text(
                  'Không tìm thấy cụm bài này (gói có thể đã bị tắt hoặc xoá).',
                  key: ValueKey('boss_missing'),
                ),
              )
            : switch (_phase) {
                _Phase.intro => _Intro(cluster: c, onStart: _start),
                _Phase.playing => _Playing(
                  cluster: c,
                  keyOf: _key,
                  onFinished: (ok, n) => unawaited(_finished(c, ok, n)),
                ),
                _Phase.result => _result(context, c),
              },
      ),
    );
  }

  Widget _result(BuildContext context, BossCluster c) {
    final passed = bossPassed(_correct, _total);
    final percent = _total == 0 ? 0 : (_correct * 100 / _total).round();
    return GameResultView(
      title: passed ? 'Đã chinh phục ${c.title}!' : 'Chưa đạt — cần đúng ≥ $bossRatioPercent%',
      scoreText: '$_correct/$_total ($percent%)',
      isNewRecord: _outcome?.isNewRecord ?? false,
      celebrate: passed,
      details: [passed ? 'Chúc mừng! Bạn đã nắm vững các bài trong cụm này.' : 'Ôn lại các bài rồi thử lại nhé.'],
      actions: [
        FilledButton.icon(
          key: const ValueKey('boss_again'),
          onPressed: () => setState(() => _phase = _Phase.intro),
          icon: const Icon(Icons.replay),
          label: Text(passed ? 'Chơi lại' : 'Thử lại'),
        ),
      ],
    );
  }
}

/// Màn giới thiệu: các bài trong cụm, tiến độ mở khoá, nút bắt đầu.
class _Intro extends ConsumerWidget {
  const _Intro({required this.cluster, required this.onStart});

  final BossCluster cluster;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(bossStatusesProvider).asData?.value[cluster.scopeKey];
    final progress = status?.progress;
    final unlocked = progress?.unlocked ?? false;
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('${cluster.title}: ${cluster.lessonRange}', style: text.titleLarge),
        const SizedBox(height: 8),
        for (final l in cluster.lessons) Text('• ${l.title}'),
        const SizedBox(height: 16),
        if (progress != null) ...[
          Text(
            'Đã đưa vào ôn tập: ${progress.done}/${progress.total} mục (${(progress.fraction * 100).round()}%)',
            key: const ValueKey('boss_progress'),
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(value: progress.fraction, minHeight: 8, borderRadius: BorderRadius.circular(4)),
          const SizedBox(height: 8),
        ],
        if (status?.conquered ?? false)
          Row(
            key: const ValueKey('boss_conquered'),
            children: [
              Icon(Icons.verified, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 6),
              const Text('Đã chinh phục'),
            ],
          ),
        const SizedBox(height: 8),
        Text(
          unlocked
              ? 'Đề gồm tối đa $bossQuestionCount câu từ vựng, Kanji và ngữ pháp của cụm. Đúng từ $bossRatioPercent% là chinh phục.'
              : 'Boss mở khoá khi ≥ $bossRatioPercent% mục của cụm này đã được đưa vào ôn tập. '
                    'Hãy học và thêm các mục của 5 bài vào ôn tập trước nhé.',
          key: ValueKey(unlocked ? 'boss_ready' : 'boss_locked'),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          key: const ValueKey('boss_start'),
          onPressed: unlocked ? onStart : null,
          icon: Icon(unlocked ? Icons.sports_martial_arts : Icons.lock_outline),
          label: Text(unlocked ? 'Bắt đầu đấu Boss' : 'Chưa mở khoá'),
        ),
      ],
    );
  }
}

/// Tải đề rồi chạy [BossPlayView]; câu sai vào Sổ lỗi sai (uid câu gốc, source `quiz`).
class _Playing extends ConsumerWidget {
  const _Playing({required this.cluster, required this.keyOf, required this.onFinished});

  final BossCluster cluster;
  final BossKey keyOf;
  final void Function(int correct, int total) onFinished;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final qs = ref.watch(bossQuestionsProvider(keyOf));
    return qs.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Không dựng được đề: $e')),
      data: (list) => list.isEmpty
          ? const Center(child: Text('Chưa đủ nội dung để ra đề Boss cho cụm này.', key: ValueKey('boss_no_questions')))
          : BossPlayView(
              questions: list,
              onAnswered: (q, correct) => unawaited(
                ref
                    .read(mistakeRepositoryProvider)
                    .recordAnswer(
                      questionUid: q.uid,
                      source: MistakeSource.quiz,
                      correct: correct,
                      itemUids: q.linkedUids,
                    ),
              ),
              onFinished: onFinished,
            ),
    );
  }
}
