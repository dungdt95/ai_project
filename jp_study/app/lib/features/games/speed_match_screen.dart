import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/m6_providers.dart';
import '../../app/m9_providers.dart';
import '../achievements/achievement_notifier.dart';
import '../../app/providers.dart';
import '../../core/clock.dart';
import '../../data/games/activity_repository.dart';
import '../../data/games/speed_match.dart';
import '../../data/games/timed_round.dart';
import 'game_result_view.dart';
import 'game_tokens.dart';

/// Ghép Kanji 60 giây (M9.2): bảng 3×4 gồm 6 Kanji + 6 nghĩa/Hán-Việt, ghép đúng ẩn cặp, hết bảng sinh bảng mới.
/// Đếm giờ theo mốc `Clock`; chỉ đọc `srs_cards`, không ghi (DEV_RULES §8.1).
class SpeedMatchScreen extends ConsumerStatefulWidget {
  const SpeedMatchScreen({super.key});

  @override
  ConsumerState<SpeedMatchScreen> createState() => _SpeedMatchScreenState();
}

enum _Phase { setup, playing, result }

class _SpeedMatchScreenState extends ConsumerState<SpeedMatchScreen> {
  String? _packId;
  _Phase _phase = _Phase.setup;
  SpeedMatchGame? _game;
  TimedRound? _round;
  Timer? _ticker;
  RecordOutcome? _outcome;
  Set<int> _flashWrong = const {};
  bool _finishing = false;

  int get _now => ref.read(appEnvProvider).clock.nowMs();

  String get _scope => _packId == null ? 'all' : 'pack:$_packId';

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _start(List<MatchCard> pool) {
    _ticker?.cancel();
    setState(() {
      _game = SpeedMatchGame(pool: pool, random: ref.read(gameRandomProvider));
      _round = TimedRound(startMs: _now);
      _phase = _Phase.playing;
      _outcome = null;
      _flashWrong = const {};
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

  void _onTap(int i) {
    final game = _game;
    if (game == null || _phase != _Phase.playing) return;
    if (_round!.isOver(_now)) {
      unawaited(_finish());
      return;
    }
    final before = game.selected;
    final event = game.tap(i);
    final fb = ref.read(feedbackServiceProvider);
    setState(() {
      _flashWrong = event == MatchEvent.mismatch ? {?before, i} : const {};
    });
    if (event == MatchEvent.matched) fb.correct();
    if (event == MatchEvent.mismatch) fb.wrong();
  }

  Future<void> _finish() async {
    if (_finishing || _phase != _Phase.playing) return;
    _finishing = true;
    _ticker?.cancel();
    final game = _game!;
    final outcome = await ref
        .read(activityRepositoryProvider)
        .record(
          kind: ActivityKind.speedMatch,
          scopeKey: _scope,
          score: game.score,
          maxScore: game.attempts,
          durationMs: _round!.durationMs,
        );
    ref.read(feedbackServiceProvider).sessionDone();
    ref.invalidate(gameBestProvider);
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
    appBar: AppBar(title: const Text('Ghép Kanji 60 giây')),
    body: switch (_phase) {
      _Phase.setup => _setup(context),
      _Phase.playing => _play(context),
      _Phase.result => _result(context),
    },
  );

  Widget _setup(BuildContext context) {
    final packs = [
      for (final p in ref.watch(installedPacksProvider).asData?.value ?? const [])
        if (p.isEnabled) p,
    ];
    final pack = packs.any((p) => p.packId == _packId) ? _packId : null;
    final pool = ref.watch(speedMatchPoolProvider(pack));
    final best = ref.watch(gameBestProvider((kind: ActivityKind.speedMatch, scope: _scope))).asData?.value;
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Ghép chữ Kanji với nghĩa/Hán-Việt thật nhanh trong 60 giây. Mỗi cặp đúng được 1 điểm.',
          style: text.bodyLarge,
        ),
        const SizedBox(height: 12),
        if (packs.length > 1)
          DropdownButton<String?>(
            key: const ValueKey('speed_pack'),
            isExpanded: true,
            value: pack,
            items: [
              const DropdownMenuItem(value: null, child: Text('Tất cả gói đang bật')),
              for (final p in packs) DropdownMenuItem(value: p.packId, child: Text(p.name)),
            ],
            onChanged: (v) => setState(() => _packId = v),
          ),
        const SizedBox(height: 8),
        Text(
          best == null ? 'Chưa có kỷ lục.' : 'Kỷ lục: $best cặp',
          key: const ValueKey('speed_best'),
          style: text.titleMedium,
        ),
        const SizedBox(height: 16),
        pool.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Text('Không tải được danh sách Kanji: $e'),
          data: (cards) => SpeedMatchGame.canPlay(cards)
              ? FilledButton.icon(
                  key: const ValueKey('speed_start'),
                  onPressed: () => _start(cards),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Bắt đầu'),
                )
              : Text(
                  'Cần ít nhất $matchPairsPerBoard chữ Kanji đã học (đã thêm vào ôn tập) để chơi. '
                  'Hãy học thêm Kanji rồi quay lại nhé.',
                  key: const ValueKey('speed_need_more'),
                ),
        ),
      ],
    );
  }

  Widget _play(BuildContext context) {
    final game = _game!;
    final scheme = Theme.of(context).colorScheme;
    final remaining = _round!.remainingSeconds(_now);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.timer_outlined, color: remaining <= 10 ? scheme.error : null),
              const SizedBox(width: 4),
              Text(
                '${remaining}s',
                key: const ValueKey('speed_timer'),
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(color: remaining <= 10 ? scheme.error : null),
              ),
              const Spacer(),
              Text(
                'Cặp đúng: ${game.score}',
                key: const ValueKey('speed_score'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(value: _round!.remainingMs(_now) / _round!.durationMs, minHeight: 6),
          const SizedBox(height: 12),
          Expanded(
            child: GridView.count(
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.1,
              children: [for (var i = 0; i < game.tiles.length; i++) _tile(context, game, i)],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, SpeedMatchGame game, int i) {
    final scheme = Theme.of(context).colorScheme;
    final t = game.tiles[i];
    if (game.matchedTiles.contains(i)) return SizedBox.shrink(key: ValueKey('speed_tile_$i'));
    final selected = game.selected == i;
    final wrong = _flashWrong.contains(i);
    final bg = wrong
        ? GameColors.wrong(scheme)
        : selected
        ? scheme.primaryContainer
        : scheme.surfaceContainerHighest;
    return Material(
      key: ValueKey('speed_tile_$i'),
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: selected ? scheme.primary : bg, width: 2),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _onTap(i),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Text(
              t.text,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: t.isKanji ? 34 : 16, color: GameColors.onColor(bg)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _result(BuildContext context) {
    final game = _game!;
    final o = _outcome!;
    final acc = game.attempts == 0 ? 0 : (game.score * 100 / game.attempts).round();
    return GameResultView(
      title: 'Hết giờ!',
      scoreText: '${game.score} cặp',
      isNewRecord: o.isNewRecord,
      bestText: o.previousBest == null ? null : 'Kỷ lục cũ: ${o.previousBest} cặp',
      details: ['Số lần ghép: ${game.attempts} · chính xác $acc%', 'Số bảng đã chơi: ${game.boards}'],
      actions: [
        FilledButton.icon(
          key: const ValueKey('speed_again'),
          onPressed: () => setState(() => _phase = _Phase.setup),
          icon: const Icon(Icons.replay),
          label: const Text('Chơi lại'),
        ),
      ],
    );
  }
}
