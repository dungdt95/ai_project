import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jpack_core/jpack_core.dart';

import '../../app/m6_providers.dart';
import '../../app/m9_providers.dart';
import '../achievements/achievement_notifier.dart';
import '../../app/providers.dart';
import '../../app/study_providers.dart';
import '../../core/clock.dart';
import '../../data/games/activity_repository.dart';
import '../../data/games/conj_question.dart';
import '../../data/games/timed_round.dart';
import '../../data/mistakes/mistake_repository.dart';
import '../widgets/combo_badge.dart';
import '../../data/gamification/combo_tracker.dart';
import 'game_result_view.dart';
import 'game_tokens.dart';

/// Đấu trường Chia thể 60 giây (M9.4): `書きます → Thể て ?`, 4 lựa chọn, càng nhiều câu đúng càng tốt.
/// Sai → Sổ lỗi sai (`conj:<vocab_uid>:<form>`, source `drill`, `linked_uids = [vocab_uid]`). Giờ theo `Clock`.
class ConjBlitzScreen extends ConsumerStatefulWidget {
  const ConjBlitzScreen({super.key});

  @override
  ConsumerState<ConjBlitzScreen> createState() => _ConjBlitzScreenState();
}

enum _Phase { setup, playing, result }

class _ConjBlitzScreenState extends ConsumerState<ConjBlitzScreen> {
  final Set<ConjForm> _forms = {};
  _Phase _phase = _Phase.setup;
  ConjBlitzGame? _game;
  TimedRound? _round;
  Timer? _ticker;
  McqQuestion? _q;
  String? _last;
  bool _lastCorrect = false;
  bool _finishing = false;
  RecordOutcome? _outcome;
  var _combo = ComboTracker();
  String? _error;

  int get _now => ref.read(appEnvProvider).clock.nowMs();

  String get _scope => conjScopeKey(_forms);

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _start(List<ConjWord> words) {
    final game = ConjBlitzGame(words: words, forms: {..._forms}, random: ref.read(gameRandomProvider));
    final q = game.next();
    if (q == null) {
      setState(() => _error = 'Chưa có động từ/tính từ nào chia được theo thể đã chọn trong các gói đang bật.');
      return;
    }
    _ticker?.cancel();
    setState(() {
      _error = null;
      _game = game;
      _q = q;
      _last = null;
      _round = TimedRound(startMs: _now);
      _combo = ComboTracker();
      _phase = _Phase.playing;
      _finishing = false;
    });
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
  }

  /// Chỉ để vẽ lại đồng hồ; thời gian còn lại luôn tính từ mốc `Clock`, không đếm tick.
  void _tick() {
    if (!mounted) return;
    if (_round!.isOver(_now)) {
      unawaited(_finish());
    } else {
      setState(() {});
    }
  }

  void _answer(int i) {
    final q = _q, game = _game;
    if (q == null || game == null || _phase != _Phase.playing) return;
    if (_round!.isOver(_now)) {
      unawaited(_finish());
      return;
    }
    final correct = i == q.correctIndex;
    game.record(q.uid, correct: correct);
    final fb = ref.read(feedbackServiceProvider);
    if (_combo.record(positive: correct) case final n?) {
      fb.comboMilestone(n);
    } else if (correct) {
      fb.correct();
    } else {
      fb.wrong();
    }
    // Ghi ngay để thoát giữa chừng vẫn không mất câu sai.
    unawaited(
      ref
          .read(mistakeRepositoryProvider)
          .recordAnswer(questionUid: q.uid, source: MistakeSource.drill, correct: correct, itemUids: q.linkedUids),
    );
    setState(() {
      _lastCorrect = correct;
      _last = correct ? 'Đúng!' : 'Sai — đáp án: ${q.options[q.correctIndex]}';
      _q = game.next();
    });
  }

  Future<void> _finish() async {
    if (_finishing || _phase != _Phase.playing) return;
    _finishing = true;
    _ticker?.cancel();
    final game = _game!;
    final outcome = await ref
        .read(activityRepositoryProvider)
        .record(
          kind: ActivityKind.conjBlitz,
          scopeKey: _scope,
          score: game.score,
          maxScore: game.answered,
          durationMs: _round!.durationMs,
        );
    ref.read(feedbackServiceProvider).sessionDone();
    ref.invalidate(gameBestProvider);
    ref.invalidate(mistakeEntriesProvider);
    if (mounted) {
      setState(() {
        _outcome = outcome;
        _phase = _Phase.result;
      });
      unawaited(checkAchievements(ref, context));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Chia thể 60 giây')),
    body: switch (_phase) {
      _Phase.setup => _setup(context),
      _Phase.playing => _play(context),
      _Phase.result => _result(context),
    },
  );

  Widget _formChips(String title, List<ConjForm> forms) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleSmall),
      Wrap(
        spacing: 8,
        children: [
          for (final f in forms)
            FilterChip(
              key: ValueKey('conj_form_${f.id}'),
              label: Text(f.label),
              selected: _forms.contains(f),
              onSelected: (v) => setState(() => v ? _forms.add(f) : _forms.remove(f)),
            ),
        ],
      ),
    ],
  );

  Widget _setup(BuildContext context) {
    final words = ref.watch(conjWordsProvider(null));
    final best = ref.watch(gameBestProvider((kind: ActivityKind.conjBlitz, scope: _scope))).asData?.value;
    final text = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            'Cho thể ます (hoặc thể từ điển với tính từ), chọn đúng thể được yêu cầu. 60 giây, càng nhiều câu đúng càng tốt.',
            style: text.bodyLarge,
          ),
          Text('Thể muốn luyện (không chọn = tất cả)', style: text.titleMedium),
          _formChips('Động từ', ConjForm.verbForms),
          _formChips('Tính từ', ConjForm.adjectiveForms),
          Text(
            best == null ? 'Chưa có kỷ lục.' : 'Kỷ lục: $best câu đúng',
            key: const ValueKey('conj_best'),
            style: text.titleMedium,
          ),
          words.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text('Không tải được từ vựng: $e'),
            data: (list) => list.isEmpty
                ? const Text(
                    'Chưa có động từ hoặc tính từ nào để chia. Hãy nạp và bật gói có từ vựng loại này.',
                    key: ValueKey('conj_need_more'),
                  )
                : FilledButton.icon(
                    key: const ValueKey('conj_start'),
                    onPressed: () => _start(list),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Bắt đầu'),
                  ),
          ),
          if (_error != null)
            Text(
              _error!,
              key: const ValueKey('conj_error'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    );
  }

  Widget _play(BuildContext context) {
    final game = _game!;
    final q = _q;
    final scheme = Theme.of(context).colorScheme;
    final remaining = _round!.remainingSeconds(_now);
    final urgent = remaining <= 10;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            children: [
              Icon(Icons.timer_outlined, color: urgent ? scheme.error : null),
              const SizedBox(width: 4),
              Text(
                '${remaining}s',
                key: const ValueKey('conj_timer'),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: urgent ? scheme.error : null),
              ),
              const Spacer(),
              ComboBadge(combo: _combo.current),
              const SizedBox(width: 8),
              Text(
                'Đúng: ${game.score}',
                key: const ValueKey('conj_score'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ],
          ),
          LinearProgressIndicator(value: _round!.remainingMs(_now) / _round!.durationMs, minHeight: 6),
          SizedBox(
            height: 28,
            child: _last == null
                ? null
                : Text(
                    _last!,
                    key: const ValueKey('conj_last'),
                    style: TextStyle(color: _lastCorrect ? GameColors.correct(scheme) : scheme.error),
                  ),
          ),
          if (q != null) ...[
            Text(
              q.promptJp,
              key: const ValueKey('conj_prompt'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 4),
            for (var i = 0; i < q.options.length; i++)
              OutlinedButton(
                key: ValueKey('conj_option_$i'),
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                onPressed: () => _answer(i),
                child: Text(q.options[i], style: Theme.of(context).textTheme.titleLarge),
              ),
          ],
        ],
      ),
    );
  }

  Widget _result(BuildContext context) {
    final game = _game!;
    final o = _outcome!;
    final acc = game.answered == 0 ? 0 : (game.score * 100 / game.answered).round();
    return GameResultView(
      title: 'Hết giờ!',
      scoreText: '${game.score} câu đúng',
      isNewRecord: o.isNewRecord,
      bestText: o.previousBest == null ? null : 'Kỷ lục cũ: ${o.previousBest} câu',
      details: [
        'Đã trả lời ${game.answered} câu · chính xác $acc% · combo cao nhất x${_combo.max}',
        if (game.wrongUids.isNotEmpty) '${game.wrongUids.length} câu sai đã vào Sổ lỗi sai để luyện lại.',
      ],
      actions: [
        FilledButton.icon(
          key: const ValueKey('conj_again'),
          onPressed: () => setState(() => _phase = _Phase.setup),
          icon: const Icon(Icons.replay),
          label: const Text('Chơi lại'),
        ),
      ],
    );
  }
}
