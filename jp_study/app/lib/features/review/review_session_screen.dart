import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/m6_providers.dart';
import '../../app/m7_providers.dart';
import '../../app/providers.dart';
import '../../app/study_providers.dart';
import '../../core/interval_format.dart';
import '../../data/settings/settings_repository.dart' show defaultDailyCardGoal;
import '../../data/srs/review_mode.dart';
import '../../data/srs/review_service.dart';
import '../../data/srs/session_planner.dart';
import '../../data/srs/session_summary.dart';
import '../../data/srs/srs_scheduler.dart';
import '../achievements/achievement_notifier.dart';
import '../widgets/combo_badge.dart';
import 'review_card_face.dart';
import 'review_session.dart';
import 'review_summary_view.dart';

/// Phiên ôn tập: hằng ngày (hạn + thẻ mới) hoặc Cram Mode theo bài/gói.
class ReviewSessionScreen extends ConsumerStatefulWidget {
  const ReviewSessionScreen({
    super.key,
    this.filter = ReviewTypeFilter.all,
    this.cram = false,
    this.quick = false,
    this.packId,
    this.lessonUid,
  });

  final ReviewTypeFilter filter;
  final bool cram;

  /// "Học nhanh 3 phút": 8 thẻ ưu tiên nhất, ghi `activity_records(quick_session)` khi xong.
  final bool quick;
  final String? packId, lessonUid;

  @override
  ConsumerState<ReviewSessionScreen> createState() => _ReviewSessionScreenState();
}

class _ReviewSessionScreenState extends ConsumerState<ReviewSessionScreen> {
  ReviewSession? _session;
  Object? _error;
  bool _revealed = false;
  bool _busy = false;

  // Chế độ gõ kana (M7.3): kết quả kiểm tra của thẻ hiện tại (null = chưa kiểm/không phải chế độ gõ).
  bool? _typingResult;
  bool _typingAccepted = false;
  final _watch = Stopwatch();

  // Tổng kết (M6.4).
  int _goalBefore = 0, _goalAfter = 0, _goal = defaultDailyCardGoal;
  bool _hasMore = false, _finishHandled = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final svc = ref.read(reviewServiceProvider);
      final entries = widget.cram
          ? await svc.cramQueue(packId: widget.packId, lessonUid: widget.lessonUid, filter: widget.filter)
          : await svc.buildSession(
              limit: widget.quick ? quickSessionSize : ref.read(settingsProvider).sessionChunkSize,
              filter: widget.filter,
            );
      final goalBefore = await ref.read(habitServiceProvider).todayActivity();
      if (!mounted) return;
      setState(() {
        _goalBefore = goalBefore;
        _finishHandled = false;
        _hasMore = false;
        _revealed = false;
        _typingResult = null;
        _typingAccepted = false;
        _session = ReviewSession(
          service: svc,
          entries: entries,
          clock: ref.read(appEnvProvider).clock,
          cram: widget.cram,
        );
        _watch.start();
      });
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _rate(int rating) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final s = _session!;
      await s.rate(rating, durationMs: _watch.elapsedMilliseconds);
      final fb = ref.read(feedbackServiceProvider);
      if (s.lastMilestone case final n?) {
        fb.comboMilestone(n);
      } else if (_typingResult != null) {
        // Chế độ gõ đã phát đúng/sai lúc kiểm tra, không phát lại.
      } else if (rating >= SrsRating.hard) {
        fb.correct();
      } else {
        fb.wrong();
      }
      if (s.finished) await _onFinished(s);
    } finally {
      _watch
        ..reset()
        ..start();
      if (mounted) {
        setState(() {
          _busy = false;
          _revealed = false;
          _typingResult = null;
          _typingAccepted = false;
        });
      }
    }
  }

  /// Phiên xong: tiếng chúc mừng, tiến độ mục tiêu ngày, ghi Học nhanh, xem còn thẻ không.
  Future<void> _onFinished(ReviewSession s) async {
    if (_finishHandled) return;
    _finishHandled = true;
    ref.read(feedbackServiceProvider).sessionDone();
    final habit = ref.read(habitServiceProvider);
    final after = await habit.todayActivity();
    final goal = await habit.goal();
    final summary = s.stats.build();
    if (widget.quick && !widget.cram) {
      await habit.recordActivity(
        kind: 'quick_session',
        scopeKey: 'all',
        score: summary.remembered,
        maxScore: summary.reviewed,
        durationMs: summary.durationMs,
      );
    }
    final more = widget.cram ? 0 : (await ref.read(reviewServiceProvider).buildQueue(filter: widget.filter)).all.length;
    ref.invalidate(habitSnapshotProvider);
    if (mounted) {
      setState(() {
        _goalAfter = after;
        _goal = goal;
        _hasMore = more > 0;
      });
      unawaited(checkAchievements(ref, context));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _session;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.cram
              ? 'Ôn tự do (Cram)'
              : widget.quick
              ? 'Học nhanh 3 phút'
              : 'Ôn tập',
        ),
      ),
      body: _error != null
          ? Center(child: Text('Không mở được phiên ôn: $_error'))
          : s == null
          ? const Center(child: CircularProgressIndicator())
          : s.total == 0
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  widget.cram
                      ? 'Chưa có thẻ nào trong phạm vi này. Hãy thêm thẻ từ flashcard trước.'
                      : 'Hôm nay không còn thẻ nào cần ôn.',
                  key: const ValueKey('review_empty'),
                ),
              ),
            )
          : s.finished
          ? ReviewSummaryView(
              summary: s.stats.build(),
              cram: widget.cram,
              goalText: goalProgressText(before: _goalBefore, after: _goalAfter, goal: _goal),
              hasMore: _hasMore,
              onContinue: () {
                setState(() => _session = null);
                _load();
              },
            )
          : _body(s),
    );
  }

  Widget _body(ReviewSession s) {
    final e = s.current!;
    final intervals = widget.cram || !_revealed ? null : s.intervals(e);
    final mode = ref.watch(cardPlanProvider((uid: e.uid, type: e.type, reps: e.state.reps)))?.mode ?? ReviewMode.flip;
    // Gõ sai (chưa bấm 'Tôi gõ nhầm'): chỉ cho chấm Quên.
    final locked = _typingResult == false && !_typingAccepted;
    return Column(
      children: [
        LinearProgressIndicator(value: s.total == 0 ? 0 : (s.total - s.remaining).clamp(0, s.total) / s.total),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 12,
            children: [
              Text('Còn ${s.remaining} thẻ', key: const ValueKey('review_remaining')),
              ComboBadge(combo: s.stats.combo.current),
            ],
          ),
        ),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ReviewCardFace(
                key: ValueKey('${e.uid}#${s.reviewed}'),
                entry: e,
                revealed: _revealed,
                onTypingChecked: _onTypingChecked,
              ),
            ),
          ),
        ),
        Padding(padding: const EdgeInsets.all(16), child: _bottomBar(mode, intervals, locked)),
      ],
    );
  }

  void _onTypingChecked(bool correct) {
    final fb = ref.read(feedbackServiceProvider);
    correct ? fb.correct() : fb.wrong();
    setState(() {
      _typingResult = correct;
      _revealed = true;
    });
  }

  Widget _bottomBar(ReviewMode mode, Map<int, Duration>? intervals, bool locked) {
    if (!_revealed) {
      // Chế độ gõ có nút 'Kiểm tra' riêng trong thẻ.
      if (mode == ReviewMode.typing) return const SizedBox.shrink();
      return SizedBox(
        width: double.infinity,
        child: FilledButton(
          key: const ValueKey('show_answer'),
          onPressed: () => setState(() => _revealed = true),
          child: const Text('Hiện đáp án'),
        ),
      );
    }
    final buttons = widget.cram
        ? Row(
            spacing: 12,
            children: [
              _rateButton('Chưa nhớ', SrsRating.again, null),
              _rateButton('Đã nhớ', SrsRating.good, null, enabled: !locked),
            ],
          )
        : Row(
            spacing: 8,
            children: [
              _rateButton('Quên', SrsRating.again, intervals![SrsRating.again]),
              _rateButton('Khó', SrsRating.hard, intervals[SrsRating.hard], enabled: !locked),
              _rateButton('Tốt', SrsRating.good, intervals[SrsRating.good], enabled: !locked),
              _rateButton('Dễ', SrsRating.easy, intervals[SrsRating.easy], enabled: !locked),
            ],
          );
    if (!locked) return buttons;
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        OutlinedButton(
          key: const ValueKey('typing_accept'),
          onPressed: _busy
              ? null
              : () {
                  ref.read(feedbackServiceProvider).correct();
                  setState(() => _typingAccepted = true);
                },
          child: const Text('Tôi gõ nhầm, chấp nhận'),
        ),
        buttons,
      ],
    );
  }

  Widget _rateButton(String label, int rating, Duration? interval, {bool enabled = true}) => Expanded(
    child: FilledButton.tonal(
      key: ValueKey('rate_$rating'),
      onPressed: _busy || !enabled ? null : () => _rate(rating),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label),
          if (interval != null) Text(formatInterval(interval), style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    ),
  );
}
